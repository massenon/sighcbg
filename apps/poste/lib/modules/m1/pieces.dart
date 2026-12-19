import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_parametres.dart' show seuilClinique;
import '../../donnees/lecture_factures_poste.dart' show avecServiceDesLignes;
import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../cfg/cfa_texte_vigueur.dart' show cleTexteType, variablesInsertables;
import '../m2/cs_commun.dart' show mentionSignatureOrdre;
import 'commun_m1.dart';

String _t(Object? v, [String vide = '—']) => patVrai(v) ? '$v' : vide;

/// Le profil peut-il RÉDIGER le texte d'un certificat médical ? Le geste réservé `certificat_rediger_texte` (matrice en force : fiche de rôle, rôle archivé, activité fermée) ET la lecture des
/// renseignements médicaux (`notes_consultation`) : jamais un nom de rôle. Relu à chaque appel.
bool peutRedigerTexteCertificat(ContexteEcran c) {
  final mat = c.donnees?.matrice;
  return DroitsGestes(fiches: c.magasin.collection('rbac').actives, estArchive: mat?.estArchive, ecranActif: mat?.ecranActif).peut(c.role, gesteCertificatRediger) &&
      AccesSensible.de(c).peut('notes_consultation');
}

/// Les types de pièce COURANTS : la collection `typesPiece` (types actifs) et RIEN d'autre (Direction, 25/11/2026 : aucune liste de types en dur ; le jeu livré n'en porte plus). Un poste neuf
/// n'a aucun type : les écrans le disent par leur état vide ; un type ajouté, modifié, archivé ou restauré à « Types de pièces certifiantes » apparaît ou disparaît aussitôt (les écrans
/// écoutent la collection).
List<PatTypePiece> typesPiece(Magasin m) => patTypesPieceDe(m.collection('typesPiece').actives);

/// La TRAME du type [typeId] : le champ `trame` de sa fiche (en base) ou le défaut du domaine (attestation de grossesse, repos, initial, guérison) ; `null` : corps libre.
String? trameDuType(Magasin m, String typeId) => patTrameDuType(typeId, m.collection('typesPiece').parId(typeId));

/// LA REPRISE DES TRAMES d'un poste déjà chargé (avant le 25/11/2026, l'attestation de grossesse livrée recevait sa trame d'une table du code) : non destructive, une fois, journalisée
/// (`patTramesAReprendre`). Les types créés le 23/11/2026 (repos, initial, guérison) ne sont plus amorcés : ils sont au classeur des types, rechargé par l'import. Rend le nombre de fiches reprises.
int reprendreTramesTypesPiece(Magasin m) {
  final col = m.collection('typesPiece');
  final patchs = patTramesAReprendre(col.toutes);
  for (final e in patchs.entries) {
    col.mettreAJour(e.key, e.value, journaliser: false);
    m.journaliser('Reprise de la trame d’un type de pièce', 'CFG', 'typesPiece', e.key, null, {...e.value, 'motif': 'Trame portée en base (elle venait d’une table du code avant le 25/11/2026)'});
  }
  return patchs.length;
}

/// La ligne de GRILLE d'un type de pièce, au prix du RÉFÉRENTIEL en vigueur à [date] (la date de délivrance : le prix d'une pièce est celui de sa date).
Fiche? _tarif(Magasin m, String? code, DateTime date) => code == null ? null : TarifsPoste.entreeGrille(m, code, aujourdhui: date, date: date);

/// « Corriger (nouveau certificat) » : une pièce délivrée ne se réécrit pas. La correction délivre un NOUVEAU certificat (numéro neuf, texte, signataire, date et destinataire corrigés) qui référence
/// l'ancien ; l'ancien est ARCHIVÉ avec le motif (RG-14, annulable), jamais supprimé. La pièce de caisse reste celle de l'ancienne : rien n'est refacturé. Réservé au geste
/// `certificat_rediger_texte` (relu au moment d'agir) : refus nommé sinon.
void corrigerPiece(BuildContext ctx, ContexteEcran c, Fiche ancienne) {
  void refuser(String code, String motif, String geste) =>
      ToastsSigh.afficher(ctx, 'Correction refusée.', type: TypeToast.erreur, detail: '$code — $motif $geste', duree: const Duration(seconds: 10));
  if (!c.droit.editer || !peutRedigerTexteCertificat(c)) {
    refuser(codeCertificatTexteReserve, 'Corriger le texte d’un certificat est réservé.', 'Demander à la Direction d’accorder « Rédiger le texte d’un certificat » à ce rôle (fiche de droits).');
    return;
  }
  final m = c.magasin;
  final medecins = [
    for (final a in m.collection('personnel').actives)
      if (a['fonction'] == 'medecin') OptionChamp('${a['nomComplet']}', '${a['nomComplet']} — ${a['poste']}')
  ];
  final defs = <ChampDef>[
    const ChampDef.section('Certificat corrigé'),
    const ChampDef(
        nom: 'contenu',
        libelle: 'Texte du certificat corrigé',
        type: TypeChamp.textarea,
        lignes: 6,
        col: ColChamp.plein,
        requis: true,
        aide: 'Le texte complet tel qu’il sera imprimé sur le nouveau certificat.'),
    ChampDef(nom: 'medecin', libelle: 'Médecin signataire', type: TypeChamp.select, requis: true, options: medecins),
    const ChampDef(nom: 'dateDelivrance', libelle: 'Date de délivrance', type: TypeChamp.date, requis: true),
    const ChampDef(nom: 'remisA', libelle: 'Remis à', aide: 'L’intéressé lui-même, ou la personne nommément désignée.'),
    const ChampDef(
        nom: 'motif',
        libelle: 'Motif de la correction',
        type: TypeChamp.textarea,
        lignes: 2,
        col: ColChamp.plein,
        requis: true,
        aide: 'Consigné avec l’ancien certificat, archivé et conservé.'),
  ];
  final ctl = ControleurFormulaire(defs, {
    'contenu': '${ancienne['contenu'] ?? ''}',
    'medecin': '${ancienne['medecin'] ?? ''}',
    'dateDelivrance': iso(c.aujourdhui),
    'remisA': '${ancienne['remisA'] ?? ''}',
    'motif': '',
  });
  afficherModale<void>(ctx,
      titre: 'Corriger — nouveau certificat',
      sousTitre: '${ancienne['reference']} : l’ancien certificat est archivé avec le motif, le nouveau le référence.',
      taille: TailleModale.lg,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Délivrer le certificat corrigé',
                icone: LucideIcons.save,
                onPressed: () {
                  final brut = ctl.valider();
                  if (brut == null) {
                    ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  final s = convertirSaisie(defs, brut);
                  // La pièce relue au moment d'agir : elle a pu être archivée ou remplacée depuis l'ouverture du formulaire.
                  final courante = m.collection('pieces').parId(ancienne['id']) ?? ancienne;
                  final refus = patRefusCorrection(courante, motif: '${s['motif'] ?? ''}', contenu: '${s['contenu'] ?? ''}');
                  if (refus != null) {
                    ToastsSigh.afficher(ctx, 'Correction refusée.', type: TypeToast.erreur, detail: '${refus.code} — ${refus.motif} ${refus.geste}', duree: const Duration(seconds: 10));
                    return;
                  }
                  final types = typesPiece(m).where((x) => x.id == courante['typeId']);
                  if (types.isEmpty) {
                    refuser('TYPE_PIECE_INCONNU', 'Le type de cette pièce n’existe plus.', 'Délivrer une nouvelle pièce d’un type existant.');
                    return;
                  }
                  final col = m.collection('pieces');
                  final nu = patNumeroter(types.first, col.toutes, c.aujourdhui.year);
                  final fiche = patFicheCorrection(courante,
                      contenu: '${s['contenu']}',
                      medecin: '${s['medecin'] ?? ''}',
                      dateDelivrance: '${s['dateDelivrance'] ?? iso(c.aujourdhui)}',
                      remisA: '${s['remisA'] ?? ''}',
                      motif: '${s['motif']}',
                      numero: nu.numero,
                      annee: nu.annee,
                      reference: nu.reference);
                  fermer();
                  final ins = col.inserer({'statut': 'actif', ...fiche}, prefixe: 'PCE');
                  final motif = 'Remplacé par ${nu.reference} : ${'${s['motif']}'.trim()}';
                  final restaurer = col.archiver(courante['id']);
                  col.mettreAJour(courante['id'], {'_motifArchivage': motif, 'remplaceePar': ins.fiche['id'], 'remplaceeParReference': nu.reference});
                  ToastsSigh.afficher(ctx, 'Certificat corrigé : ${nu.reference}.',
                      type: TypeToast.succes,
                      detail: 'L’ancien certificat ${courante['reference']} est archivé et conservé.',
                      annuler: () {
                        ins.annuler();
                        restaurer();
                        col.mettreAJour(courante['id'], {'remplaceePar': null, 'remplaceeParReference': null});
                      },
                      messageAnnulation: 'Correction annulée — l’ancien certificat est rétabli.');
                }),
          ]);
}

class EcranPieces extends StatelessWidget with EcranMaquette {
  const EcranPieces({super.key});

  @override
  String get description => 'Délivrance, numérotation et impression des pièces certifiantes de la clinique.';

  // Le bandeau d'aide de cet écran (« Chaque pièce reçoit un numéro d'ordre dans l'année… ») est SUPPRIMÉ (Direction, 24/11/2026) : le texte seul, les règles restent.

  /// La commande « Nouvelle pièce » du héros : ouvre le formulaire de délivrance du registre affiché ; ABSENTE (`null`) sans le droit d'écrire l'écran, et sans AUCUN type de pièce courant
  /// (on ne délivre qu'une pièce d'un type existant : l'écran dit alors où les créer).
  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.maybeOf(context);
    if (c == null || !c.droit.editer || typesPiece(c.magasin).isEmpty) return null;
    return () => _controleurNouveau.ouvrir();
  }

  static final ControleurNouveauM1 _controleurNouveau = ControleurNouveauM1();

  /// Le type CHOISI ailleurs (carte d'un type à « Tarifs des certificats & attestations ») : la délivrance part de lui. Consommé à l'ouverture du formulaire.
  static String? _typeDemande;

  /// Délivrer une pièce du type [typeId] : ouvre ce registre et son formulaire de délivrance, le type déjà choisi. Rien sans le droit d'écrire (la commande est absente en amont).
  static void delivrerDepuisType(ContexteEcran c, String typeId) {
    _typeDemande = typeId;
    c.aller('m1-pieces');
  }

  /// Les types dont le texte en vigueur est un texte RICHE à la date [jour], et leur texte : seuls ceux-ci proposent l'éditeur riche à la délivrance.
  static Map<String, String> _textesRiches(Magasin m, String jour) {
    final versions = m.collection(colModelesCertificat).actives;
    return {
      for (final t in typesPiece(m))
        if (patCorpsRicheEnVigueur(cleTexteType(m, t.id), versions, jour) case final r?) t.id: r
    };
  }

  /// Le contexte du rendu du texte riche d'une pièce en cours de délivrance : le texte à employer (celui du modèle en vigueur à la date de délivrance, ou celui que le praticien a modifié s'il a le
  /// geste de rédaction), les valeurs des variables et le rendu. `null` : le type n'a pas de texte riche en vigueur (l'ancien chemin s'applique). Aucune écriture.
  static ({String? riche, String? brut, PatRefusTexte? refus})? _rendreRiche(ContexteEcran c, Map<String, Object?> s, {Fiche? patient, String? reference, Map<String, Object?> jetons = const {}}) {
    final m = c.magasin;
    final typeId = '${s['typeId'] ?? ''}';
    final jour = '${s['dateDelivrance'] ?? iso(c.aujourdhui)}';
    final modele = patCorpsRicheEnVigueur(cleTexteType(m, typeId), m.collection(colModelesCertificat).actives, jour);
    if (modele == null) return null;
    final propose = '${s['texteRiche'] ?? ''}';
    // Sans le geste de rédaction, le texte du modèle s'applique tel quel : une valeur postée par une autre voie est ignorée.
    final corps = peutRedigerTexteCertificat(c) && !texteRicheVide(propose) ? propose : modele;
    final lisible = texteRicheRefus(corps);
    if (lisible != null) return (riche: null, brut: null, refus: (code: lisible.code, motif: lisible.motif, geste: lisible.geste));
    // L'âge déclaré d'un patient adressé de l'extérieur sert la variable {{patient_age}} à défaut de date de naissance (modèles du 10/12/2026).
    final externe = {'nom': s['extNom'], 'prenom': s['extPrenom'], 'sexe': s['extSexe'], 'adresse': s['extResidence'], 'age': s['extAge']};
    Fiche? dossier = patient;
    if (dossier == null && patVrai(s['patientCode'])) dossier = m.collection('patients').actives.where((x) => x['code'] == s['patientCode']).firstOrNull;
    final t = typesPiece(m).where((x) => x.id == typeId).firstOrNull;
    final ref = reference ?? (t == null ? '' : patNumeroter(t, m.collection('pieces').toutes, c.aujourdhui.year).reference);
    final nomMedecin = '${s['medecin'] ?? ''}';
    String? chiffre(Object? v) => v is num ? (v == v.truncate() ? '${v.truncate()}' : '$v') : (v == null ? null : '$v');
    final agentMedecin = m.collection('personnel').actives.where((a) => '${a['nomComplet']}' == nomMedecin).firstOrNull;
    final valeurs = patValeursVariables(
        patient: dossier ?? externe,
        medecin: agentMedecin,
        // Le N° d'Ordre est lu sur la fiche de SOIGNANT (`numeroOrdreDe`) ; le `numeroOrdre` de la fiche d'agent est son numéro au registre du personnel.
        numeroOrdre: numeroOrdreDe(m.collection('soignants').toutes, id: agentMedecin?['id'], nom: nomMedecin),
        nomMedecin: nomMedecin,
        reference: ref,
        dateDelivrance: jour,
        clinique: (nom: IdentiteClinique.nom, adresse: IdentiteClinique.adresse, ville: IdentiteClinique.ville),
        // Toutes les variables SAISIES du jeu (le jeu s'est enrichi le 10/12/2026 : durée, dates de début et de fin, événement, sexe de l'enfant, candidature) : la liste vient du moteur.
        saisies: {for (final v in patVariablesCertificat) if (v.saisie != null) v.cle: chiffre(s['var_${v.cle}'])});
    return patRendreContenuRiche(corps, valeurs, jetons: jetons);
  }

  static List<ChampDef> champs(ContexteEcran c, Fiche? e) {
    final edition = e != null;
    final riches = _textesRiches(c.magasin, iso(c.aujourdhui));
    final types = c.magasin.collection('typesPiece');
    final sansSignataire = [for (final t in typesPiece(c.magasin)) if (!patExigeSignataire(types.parId(t.id))) t.id];
    final nonRiches = [for (final t in typesPiece(c.magasin)) if (!riches.containsKey(t.id)) t.id];
    final peutRediger = peutRedigerTexteCertificat(c);
    final medecins = [
      for (final a in c.magasin.collection('personnel').actives)
        if (a['fonction'] == 'medecin') OptionChamp('${a['nomComplet']}', '${a['nomComplet']} — ${a['poste']}')
    ];
    const vide = (controle: 'patientCode', quand: ['']);
    return [
      // En édition, le type et le patient ne se changent pas : une pièce numérotée et facturée ne se renumérote pas, et les champs dérivés
      // (libellé, sigle, patient affiché, facture) ne seraient pas recalculés. Pour changer l'un des deux : archiver puis délivrer une nouvelle pièce.
      if (!edition) ...[
        ChampDef(
            nom: 'typeId',
            libelle: 'Type de pièce',
            type: TypeChamp.select,
            requis: true,
            options: [for (final t in typesPiece(c.magasin)) OptionChamp(t.id, t.libelle)]),
        ChampDef(
            nom: 'patientCode',
            libelle: 'Patient (dossier du répertoire)',
            type: TypeChamp.select,
            options: [const OptionChamp('', '— Aucun : patient adressé de l’extérieur —'), ...optionsPatientsM1(c.magasin)],
            aide: 'Laisser vide pour un patient qui n’a pas de dossier à la clinique.'),
      ],
      if (!edition) ...const [
        ChampDef.section('Ou patient adressé de l’extérieur (dossier créé ici)'),
        ChampDef(nom: 'extNom', libelle: 'Nom', col: ColChamp.tiers, condition: vide),
        ChampDef(nom: 'extPrenom', libelle: 'Prénoms', col: ColChamp.tiers, condition: vide),
        ChampDef(
            nom: 'extSexe',
            libelle: 'Sexe',
            type: TypeChamp.select,
            col: ColChamp.tiers,
            options: [OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')],
            condition: vide),
        ChampDef(
            nom: 'extAge',
            libelle: 'Âge déclaré',
            type: TypeChamp.nombre,
            col: ColChamp.tiers,
            aide: 'À défaut de date de naissance — c’est la réponse ordinaire au guichet.',
            condition: vide),
        ChampDef(nom: 'extTelephone', libelle: 'Téléphone', col: ColChamp.tiers, condition: vide),
        ChampDef(nom: 'extResidence', libelle: 'Résidence', col: ColChamp.tiers, condition: vide),
      ],
      const ChampDef.section('Délivrance'),
      // Un type qui n'exige pas de signataire rend le médecin facultatif ; tant que tous en exigent un, la liste présélectionne le premier comme avant.
      ChampDef(
          nom: 'medecin',
          libelle: 'Médecin signataire',
          type: TypeChamp.select,
          requis: sansSignataire.isEmpty,
          requisSi: sansSignataire.isEmpty ? null : (v) => !sansSignataire.contains('${v['typeId']}'),
          options: medecins),
      const ChampDef(nom: 'dateDelivrance', libelle: 'Date de délivrance', type: TypeChamp.date, requis: true),
      // LE TEXTE EN VIGUEUR (24/11/2026) : pour un type qui en porte un en éditeur riche, le texte du modèle est PROPOSÉ ; le rôle qui a le geste `certificat_rediger_texte` le modifie, les autres le lisent
      // (lecture seule, jamais de champ grisé caché : l'éditeur n'a ni barre d'outils ni curseur). Les variables sont rendues à la délivrance, le texte obtenu est copié sur la pièce.
      if (!edition && riches.isNotEmpty) ...[
        ChampDef(
            nom: 'texteRiche',
            libelle: 'Texte du certificat',
            type: TypeChamp.texteRiche,
            lignes: 8,
            col: ColChamp.plein,
            lectureSeule: !peutRediger,
            variables: peutRediger ? variablesInsertables() : const [],
            condition: (controle: 'typeId', quand: riches.keys.toList()),
            propositionDepend: 'typeId',
            proposition: (v) => riches['${v['typeId']}'] ?? '',
            aide: peutRediger
                ? 'Le texte en vigueur du type, modifiable pour cette pièce. Les variables {{…}} sont remplacées par les valeurs réelles à la délivrance.'
                : 'Le texte en vigueur du type, en lecture seule : le droit de rédiger le texte d’un certificat est réservé.'),
        for (final v in patVariablesCertificat)
          if (v.saisie != null)
            ChampDef(
                nom: 'var_${v.cle}',
                libelle: v.libelle,
                type: switch (v.saisie) { 'nombre' => TypeChamp.nombre, 'date' => TypeChamp.date, _ => TypeChamp.texte },
                col: ColChamp.tiers,
                // Le champ d'une variable saisie paraît pour les types dont le texte l'emploie ; le praticien qui rédige (il peut insérer une variable) les a toutes (10/12/2026).
                condition: (controle: 'typeId', quand: [for (final e in riches.entries) if (peutRediger || patVariablesDuTexteRiche(e.value).contains(v.cle)) e.key]),
                requisSi: (vals) => patVariablesDuTexteRiche(
                        peutRediger && !texteRicheVide('${vals['texteRiche'] ?? ''}') ? '${vals['texteRiche']}' : riches['${vals['typeId']}']).contains(v.cle),
                aide: 'Facultatif sauf si le texte emploie la variable {{${v.cle}}}.'),
      ],
      // Le corps d'un certificat est un renseignement médical (catégorie « notes et dossier de consultation ») : on ne le saisit ni ne le réécrit sans le droit de le lire.
      // (23/11/2026) Le texte se RÉDIGE avec le geste réservé `certificat_rediger_texte` : sans lui, ces champs sont ABSENTS. Une pièce délivrée ne se modifie plus (`modifiable: false`, garde du moteur).
      if (peutRediger) ...[
        if (!edition) ..._champsTrames(c),
        ChampDef(
            nom: 'contenu',
            libelle: 'Mentions portées sur la pièce',
            type: TypeChamp.textarea,
            lignes: 5,
            col: ColChamp.plein,
            // Un type à texte riche porte son texte dans l'éditeur ci-dessus : ce champ libre ne sert qu'aux autres types.
            condition: (!edition && riches.isNotEmpty) ? (controle: 'typeId', quand: nonRiches) : null,
            aide: edition
                ? 'Le corps du certificat, tel qu’il sera imprimé.'
                : 'Le corps du certificat, tel qu’il sera imprimé. Pour un type à modèle de trame, la trame est composée des mentions ci-dessus ; ce texte libre s’ajoute après.'),
      ],
      const ChampDef(nom: 'remisA', libelle: 'Remis à', aide: 'L’intéressé lui-même, ou la personne nommément désignée.'),
    ];
  }

  /// Les mentions de la TRAME de chaque type qui en porte une (champs de `cfaChampsCertificat`) : un champ par mention, visible quand le type choisi la porte. Le TERME d'un certificat de
  /// grossesse est borné par le réglage daté `consultation.termeMaxCertificatSemaines` (1 à ce maximum), lu au jour de la délivrance : plus aucune borne écrite ici.
  static List<ChampDef> _champsTrames(ContexteEcran c) {
    final m = c.magasin;
    final parChamp = <String, List<String>>{};
    for (final t in typesPiece(m)) {
      final tr = trameDuType(m, t.id);
      if (tr == null) continue;
      for (final k in patChampsTrame(tr)) {
        (parChamp[k] ??= []).add(t.id);
      }
    }
    if (parChamp.isEmpty) return const [];
    final termeMax = seuilClinique(m, cfaCleTermeMaxCertificat, c.aujourdhui);
    return [
      const ChampDef.section('Mentions du certificat (trame du type)'),
      for (final e in parChamp.entries)
        ChampDef(
            nom: 'trame_${e.key}',
            libelle: cfaChampsCertificat[e.key]?.libelle ?? e.key,
            type: switch (cfaChampsCertificat[e.key]?.type) {
              'nombre' => TypeChamp.nombre,
              'date' => TypeChamp.date,
              'select' => TypeChamp.select,
              'zone' => TypeChamp.textarea,
              _ => TypeChamp.texte,
            },
            requis: true,
            sansPreselection: true,
            col: (cfaChampsCertificat[e.key]?.plein ?? false) ? ColChamp.plein : ColChamp.demi,
            lignes: cfaChampsCertificat[e.key]?.lignes ?? 3,
            options: [for (final o in cfaChampsCertificat[e.key]?.options ?? const <String>[]) OptionChamp(o, o)],
            aide: e.key == 'termeSemaines' ? 'De 1 à $termeMax semaines (réglage « terme maximal d’un certificat de grossesse », daté).' : null,
            valider: e.key == 'termeSemaines' ? (v, _) => cfaErreurTerme(v, termeMax) : null,
            condition: (controle: 'typeId', quand: e.value)),
    ];
  }

  static String? _refuser(ContexteEcran c, Map<String, Object?> s, Fiche? e) {
    if (e != null) return null;
    final tr = trameDuType(c.magasin, '${s['typeId'] ?? ''}');
    // Seconde porte : même sans champ à l'écran (formulaire ouvert avant un retrait de droit), un certificat à trame ne se délivre pas sans le geste de rédaction. Refus nommé, rien n'est écrit.
    final reserve = patRefusTexteReserve(tr, peutRediger: peutRedigerTexteCertificat(c));
    if (reserve != null) return '${reserve.code} — ${reserve.motif} ${reserve.geste}';
    if (tr != null) {
      final r = patRefusTrame(tr, {for (final k in patChampsTrame(tr)) k: s['trame_$k']}, termeMax: seuilClinique(c.magasin, cfaCleTermeMaxCertificat, c.aujourdhui));
      if (r != null) return '${r.code} — ${r.motif} ${r.geste}';
    }
    if (!patVrai(s['patientCode']) && ('${s['extNom'] ?? ''}'.trim().isEmpty || '${s['extPrenom'] ?? ''}'.trim().isEmpty)) {
      return 'Choisir un dossier du répertoire, ou saisir le nom et les prénoms du patient adressé de l’extérieur.';
    }
    // Le signataire quand le type en exige un (seconde porte : la liste du formulaire peut être vide pour un type qui n'en exige pas).
    final signataire = patRefusSignataire(c.magasin.collection('typesPiece').parId('${s['typeId'] ?? ''}'), '${s['medecin'] ?? ''}');
    if (signataire != null) return '${signataire.code} — ${signataire.motif} ${signataire.geste}';
    // Le texte riche et ses variables : une donnée qui manque REFUSE la délivrance (rien n'est inventé), avant toute écriture (pièce, dossier externe, caisse).
    final riche = _rendreRiche(c, s, jetons: tr == null ? const {} : {for (final k in patChampsTrame(tr)) k: s['trame_$k'], 'praticien': s['medecin'], 'patient': ''});
    if (riche?.refus != null) return '${riche!.refus!.code} — ${riche.refus!.motif} ${riche.refus!.geste}';
    return null;
  }

  /// `transform` : la pièce reçoit son numéro, son patient (au besoin le dossier externe naît par la fabrique UNIQUE), son montant à la grille, et
  /// LA CAISSE EST SAISIE À LA DÉLIVRANCE — une pièce tarifée qui ne produit aucune facture compte dans les recettes une somme que personne n'a encaissée.
  static Fiche transformerPiece(ContexteEcran c, Map<String, Object?> s, Fiche? existante) {
    if (existante != null) return s;
    final m = c.magasin;
    final t = typesPiece(m).firstWhere((x) => x.id == s['typeId']);
    final patients = m.collection('patients');
    Fiche? pt = patVrai(s['patientCode'])
        ? patients.actives.where((x) => x['code'] == s['patientCode']).firstOrNull
        : null;
    if (pt == null) {
      final d = patDossierExterne({
        'nom': s['extNom'],
        'prenom': s['extPrenom'],
        'sexe': s['extSexe'],
        'age': s['extAge'],
        'telephone': s['extTelephone'],
        'residence': s['extResidence'],
        'origineDossier': 'Patient externe — délivrance d’une pièce certifiante',
      }, c.aujourdhui, patients.toutes.length);
      pt = patients.inserer(d, prefixe: 'PAT').fiche;
    }
    final nu = patNumeroter(t, m.collection('pieces').toutes, c.aujourdhui.year);
    final tarif = _tarif(m, t.tarifCode, c.aujourdhui);
    final montant = tarif == null ? null : tarif['prixNonAssure'] as num?;
    PatFacturePiece? fac;
    if (patVrai(montant)) {
      fac = patFacturerPiece(
          patient: pt,
          montant: montant,
          libelle: t.libelle,
          reference: nu.reference,
          acteCode: t.tarifCode,
          assurable: tarif?['assurable'] ?? false,
          couvertures: m.collection('couverturesAssurance').actives,
          facturesExistantes: m.collection('factures').toutes,
          nouvelId: (p) => '$p${DateTime.now().microsecondsSinceEpoch}',
          date: c.aujourdhui);
      if (fac != null) {
        m.collection('factures').inserer(avecServiceDesLignes(m, fac.facture), prefixe: 'FAC');
        m.collection('taches').inserer(fac.tache, prefixe: 'TCH');
      }
    }
    final out = {...s};
    for (final k in ['extNom', 'extPrenom', 'extSexe', 'extAge', 'extTelephone', 'extResidence']) {
      out.remove(k);
    }
    // LA TRAME : le corps de la pièce est la trame du type composée des mentions saisies (praticien et patient lus de la pièce), suivie du texte libre éventuel. Les mentions sont gardées.
    final trame = trameDuType(m, t.id);
    final valeursTrame = <String, Object?>{};
    if (trame != null) {
      for (final k in patChampsTrame(trame)) {
        valeursTrame[k] = out.remove('trame_$k');
      }
      if (valeursTrame.values.any((v) => '${v ?? ''}'.trim().isNotEmpty)) {
        // Le texte du MODÈLE en vigueur au jour de la délivrance (version datée, sinon la graine du code) est COPIÉ dans le contenu de la pièce : un modèle modifié plus tard ne la touche jamais.
        final jour = '${s['dateDelivrance'] ?? iso(c.aujourdhui)}';
        final versions = m.collection(colModelesCertificat).actives;
        out['contenu'] = patComposerContenu(trame, valeursTrame,
            praticien: '${s['medecin'] ?? ''}',
            patient: '${pt['nom']} ${pt['prenom']}',
            complement: '${s['contenu'] ?? ''}',
            modele: patCorpsModele(trame, versions, jour));
        out['modeleVersion'] = patVersionModele(trame, versions, jour);
      }
    }
    // LE TEXTE RICHE (24/11/2026) : les variables sont rendues avec les valeurs RÉELLES de la délivrance et le résultat est COPIÉ sur la pièce, figé (`contenuRiche`, et `contenu` en texte brut pour la
    // recherche et l'impression simple). `_refuser` a déjà refusé (VARIABLE_SANS_VALEUR) tout ce qui manquait : ici le rendu est complet.
    final jour = '${s['dateDelivrance'] ?? iso(c.aujourdhui)}';
    final riche = _rendreRiche(c, s,
        patient: pt, reference: nu.reference, jetons: trame == null ? const {} : {...valeursTrame, 'praticien': '${s['medecin'] ?? ''}', 'patient': '${pt['nom']} ${pt['prenom']}'});
    for (final k in ['texteRiche', for (final v in patVariablesCertificat) if (v.saisie != null) 'var_${v.cle}']) {
      out.remove(k);
    }
    if (riche != null && riche.riche != null) {
      out['contenu'] = riche.brut;
      out['contenuRiche'] = riche.riche;
      out['modeleVersion'] = patVersionModele(cleTexteType(m, t.id), m.collection(colModelesCertificat).actives, jour);
    }
    final typeFiche = m.collection('typesPiece').parId(t.id);
    final fin = patFinValidite(jour, patDelaiValiditeJours(typeFiche));
    return {
      ...out,
      if (fin != null) 'valableJusquau': fin,
      if (!patExigeSignataire(typeFiche)) 'exigeSignataire': false,
      if (trame != null && valeursTrame.values.any((v) => '${v ?? ''}'.trim().isNotEmpty)) ...{'trame': trame, 'valeursTrame': valeursTrame},
      // Prestation de grille ouverte SANS prix : la pièce le DIT (« prix à valider »), elle n'invente aucun montant et ne passe pas par la caisse.
      if (t.tarifCode != null && tarif != null && tarif['prixNonAssure'] == null) 'prixAValider': true,
      'numero': nu.numero,
      'annee': nu.annee,
      'reference': nu.reference,
      'sigle': t.sigle,
      'libelle': t.libelle,
      'direction': t.direction,
      'patientId': pt['id'],
      'patientCode': pt['code'],
      'patient': '${pt['nom']} ${pt['prenom']}',
      'patientExterne': patVrai(pt['externe']),
      'montant': montant,
      'factureId': fac?.facture['id'],
      'factureNumero': fac?.facture['numero'],
      'couverture': patCouverturePiece(tarif?['assurable']),
    };
  }

  /// Le corps de la pièce imprimée : ce que le profil ne peut pas lire n'y figure pas, il y est DIT (la pièce remise au patient ne fuit rien).
  static List<BlocPiece> blocsPiece(Fiche r, AccesSensible acces) => [
        // Le texte riche figé à la délivrance (mise en forme comprise) ; sans le droit de lire les renseignements médicaux, la mention réservée remplace le texte, comme avant.
        if (patVrai(r['contenuRiche']) && acces.peut('notes_consultation'))
          BlocRiche(texteRicheLignes('${r['contenuRiche']}'))
        else
          BlocTexte(acces.texteSi('notes_consultation', _t(r['contenu'], 'En foi de quoi la présente pièce est établie pour servir et valoir ce que de droit.'))),
        BlocTexte(acces.texteSi('couverture_assurance', _t(r['couverture'], '')), italique: true),
      ];

  static void _imprimer(BuildContext ctx, Fiche r) => afficherApercu(ctx, piece(ctx, r));

  /// La pièce certifiante complète (celle de « Imprimer ») : « Imprimer la sélection » en pose une par page.
  static PieceA4 piece(BuildContext ctx, Fiche r) {
    final acces = AccesSensible.de(ContexteEcran.of(ctx));
    return pieceM1(ctx,
        titre: '${r['libelle'] ?? ''}'.toUpperCase(),
        sousTitre: 'N°/Réf : ${r['reference']}',
        cartouche: [
          ('Patient', '${r['patient']}'),
          ('Dossier', '${r['patientCode']}'),
          ('Délivrée le', dateFrM1(r['dateDelivrance'])),
          ('Remise à', _t(r['remisA'], 'L’intéressé(e)')),
          if (patVrai(r['valableJusquau'])) ('Valable jusqu’au', dateFrM1(r['valableJusquau'])),
        ],
        blocs: blocsPiece(r, acces),
        // Un type qui n'exige pas de signataire s'imprime sans bloc de signature.
        signatures: r['exigeSignataire'] == false ? const [] : [Signature('Le Médecin', nom: '${r['medecin']}', mention: mentionSignatureOrdre(ContexteEcran.of(ctx), r['medecin']))]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection('pieces');
    // Une délivrance demandée depuis un type (autre écran) : le formulaire s'ouvre, une fois, après le premier rendu.
    if (_typeDemande != null && c.droit.editer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_typeDemande != null) _controleurNouveau.ouvrir();
      });
    }
    return ListenableBuilder(
        listenable: Listenable.merge([col, m.collection('typesPiece'), m.collection('factures'), m.collection('patients'), m.collection('rbac')]),
        builder: (context, _) {
          final aucunType = typesPiece(m).isEmpty;
          final patients = m.collection('patients').toutes;
          final factures = m.collection('factures').toutes;
          final rows = col.actives;
          final internes = rows.where((r) => !patEstExterne(r, patients)).toList();
          final externes = rows.where((r) => patEstExterne(r, patients)).toList();
          final k = patKpisPieces(rows, patients, factures, c.aujourdhui.year);
          PatStatutPiece st(Fiche r) => patStatutPiece(r, factures);
          Widget tableau(List<Fiche> l, bool archive) => RegistreM1(
                collection: col,
                archive: archive,
                entite: 'Pièce',
                lignes: (_, __) => trierPar(l, (r) => r['dateDelivrance']).reversed.toList(),
                controleurNouveau: archive || aucunType ? null : _controleurNouveau,
                libelleNouveau: aucunType ? null : 'Délivrer une pièce',
                titreNouveau: 'Délivrer un certificat ou une attestation',
                messageVide: archive ? 'Aucune pièce archivée.' : 'Aucune pièce délivrée.',
                champs: champs,
                valeursInitiales: (cc) {
                  final demande = _typeDemande;
                  _typeDemande = null;
                  return {'dateDelivrance': iso(cc.aujourdhui), 'patientCode': '', if (demande != null && typesPiece(cc.magasin).any((t) => t.id == demande)) 'typeId': demande};
                },
                refuser: _refuser,
                transformer: transformerPiece,
                etat: _imprimer,
                documentLigne: piece,
                titreDetail: (x) => '${x['libelle']}',
                // UNE PIÈCE DÉLIVRÉE EST FIGÉE (23/11/2026) : « Modifier » n'existe pas (absent, pas grisé) ; la garde du moteur (`patGardePiece`) refuse aussi toute réécriture par une autre voie.
                // On corrige par un NOUVEAU certificat qui référence l'ancien : commande réservée au geste `certificat_rediger_texte` ET au droit d'écrire l'écran.
                modifiable: false,
                actionsSup: (ctx, r) => [
                  // PDF « Enregistrer sous » (ouvert sur Téléchargements) : la même pièce qu'« Imprimer ».
                  BoutonIcone(icone: LucideIcons.fileDown, libelle: 'Enregistrer en PDF', onPressed: () => telechargerPdf(ctx, piece(ctx, r))),
                  if (!archive && c.droit.editer && patStatutSignature(r).code == 'a_signer')
                    BoutonIcone(
                        icone: LucideIcons.penLine,
                        libelle: 'Constater la signature',
                        onPressed: () {
                          final s = patConstaterSignature(r, acteur(c).nom, c.aujourdhui);
                          if (s.refus != null) {
                            ToastsSigh.afficher(ctx, s.refus!, type: TypeToast.erreur);
                            return;
                          }
                          ToastsSigh.afficher(ctx, 'Signature constatée.', type: TypeToast.succes, annuler: col.mettreAJour(r['id'], s.patch!));
                        }),
                  if (!archive && c.droit.editer && peutRedigerTexteCertificat(c))
                    BoutonIcone(
                        key: Key('piece-corriger:${r['id']}'),
                        icone: LucideIcons.fileBadge,
                        libelle: 'Corriger (nouveau certificat)',
                        onPressed: () => corrigerPiece(ctx, c, r)),
                  if (st(r).code == 'a_encaisser')
                    BoutonIcone(
                        icone: LucideIcons.coins,
                        libelle: 'Reste dû — ouvrir la caisse',
                        onPressed: () {
                          ToastsSigh.afficher(ctx, st(r).detail, type: TypeToast.attention, duree: const Duration(seconds: 8));
                          c.aller('m8-caisse');
                        }),
                ],
                detail: (ctx, x) {
                  final s = st(x);
                  final acces = AccesSensible.de(c);
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    DescListeSigh([
                      ('Référence', '${x['reference']}'),
                      ('Pièce', x['libelle']),
                      ('Patient', '${x['patient']} — ${x['patientCode']}'),
                      ('Délivrée le', dateFrM1(x['dateDelivrance'])),
                      ('Signataire', x['exigeSignataire'] == false ? 'Aucun signataire exigé' : x['medecin']),
                      if (patVrai(x['valableJusquau'])) ('Valable jusqu’au', dateFrM1(x['valableJusquau'])),
                      ('Remise à', _t(x['remisA'], 'L’intéressé(e)')),
                      ('Montant', x['montant'] == null ? (x['prixAValider'] == true ? 'prix à valider' : 'non tarifé') : money(x['montant'])),
                      ('Couverture', acces.masquerSi('couverture_assurance', _t(x['couverture']))),
                      ('Règlement', s.label),
                      ('Signature', patVrai(x['signeeLe']) ? 'Signée — constatée par ${_t(x['signeePar'])} le ${dateFrM1(x['signeeLe'])}' : patStatutSignature(x).label),
                      ('Pièce de caisse', _t(x['factureNumero'], 'aucune')),
                    ]),
                    const SizedBox(height: 12),
                    NoteSigh(s.detail.isEmpty ? '—' : s.detail, ton: tonDe(s.ton), icone: LucideIcons.coins),
                    const SizedBox(height: 8),
                    NoteSigh(
                        patVrai(x['corrige'])
                            ? 'Texte figé. Ce certificat remplace ${x['corrigeReference']} (motif : ${_t(x['motifCorrection'])}), archivé et conservé.'
                            : (patVrai(x['remplaceePar'])
                                ? 'Texte figé. Pièce remplacée par ${_t(x['remplaceeParReference'])} : conservée, archivée.'
                                : 'Texte figé : une pièce délivrée ne se réécrit pas. Une erreur se corrige par un nouveau certificat qui référence celui-ci.'),
                        icone: LucideIcons.lock),
                    if (!acces.peut('notes_consultation'))
                      sectionM1('Mentions portées', const MentionReservee('notes_consultation'))
                    else if (patVrai(x['contenuRiche']))
                      sectionM1('Texte du certificat', EditeurTexteRiche(key: Key('piece-texte:${x['id']}'), valeur: '${x['contenuRiche']}', lectureSeule: true, hauteur: 260, libelle: 'Texte du certificat'))
                    else if (patVrai(x['contenu']))
                      sectionM1('Mentions portées', paragrapheM1('${x['contenu']}')),
                  ]);
                },
                colonnes: [
                  ColonneTableau(cle: 'reference', libelle: 'Référence', rendu: (_, r) => enMono('${r['reference']}'), texte: (r) => '${r['reference']}'),
                  const ColonneTableau(cle: 'libelle', libelle: 'Pièce'),
                  ColonneTableau(
                      cle: 'patient',
                      libelle: 'Patient',
                      texte: (r) => '${r['patient']} ${r['patientCode']}',
                      rendu: (_, r) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                            Text('${r['patient']}', overflow: TextOverflow.ellipsis, style: styleM1(c: JetonsShell.slate800)),
                            Text('${r['patientCode']}', style: monoM1.copyWith(color: JetonsShell.slate400)),
                          ])),
                  ColonneTableau(
                      cle: 'origine',
                      libelle: 'Origine',
                      triable: false,
                      texte: (r) => patEstExterne(r, patients) ? 'Externe' : 'Clinique',
                      rendu: (_, r) => patEstExterne(r, patients)
                          ? const BadgeSigh('Externe', ton: TonSigh.info)
                          : const BadgeSigh('Clinique')),
                  ColonneTableau(cle: 'dateDelivrance', libelle: 'Délivrée le', texte: (r) => dateFrM1(r['dateDelivrance']), valeur: (r) => r['dateDelivrance']),
                  const ColonneTableau(cle: 'medecin', libelle: 'Signataire'),
                  ColonneTableau(
                      cle: 'montant',
                      libelle: 'Montant',
                      droite: true,
                      texte: (r) => r['montant'] == null ? '' : '${r['montant']}',
                      rendu: (_, r) => Text(r['montant'] == null ? '—' : money(r['montant'], avecDevise: false), style: styleM1())),
                  ColonneTableau(
                      cle: 'reglement',
                      libelle: 'Règlement',
                      triable: false,
                      texte: (r) => st(r).label,
                      rendu: (_, r) => BadgeSigh(st(r).label, ton: tonDe(st(r).ton))),
                  ColonneTableau(
                      cle: 'signature',
                      libelle: 'Signature',
                      triable: false,
                      texte: (r) => patStatutSignature(r).label,
                      rendu: (_, r) => BadgeSigh(patStatutSignature(r).label, ton: tonDe(patStatutSignature(r).ton))),
                ],
              );
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            bandeauLectureSeule(c),
            KpiGrilleSigh(kpis: [
              KpiSigh(
                  libelle: 'Pièces délivrées',
                  valeur: nombre(k.delivrees),
                  icone: LucideIcons.stamp,
                  indice: '${nombre(k.clinique)} clinique · ${nombre(k.externes)} externes'),
              KpiSigh(libelle: 'Sur l’exercice ${c.aujourdhui.year}', valeur: nombre(k.exercice), icone: LucideIcons.calendar, ton: TonSigh.info),
              KpiSigh(libelle: 'Encaissé', valeur: money(k.encaisse), icone: LucideIcons.coins, ton: TonSigh.succes),
              KpiSigh(
                  libelle: 'À encaisser',
                  valeur: money(k.aEncaisser),
                  icone: LucideIcons.handCoins,
                  ton: k.aEncaisser > 0 ? TonSigh.danger : TonSigh.neutre,
                  indice: k.sansPiece > 0 ? '${nombre(k.sansPiece)} pièce(s) sans pièce de caisse liée' : null),
            ]),
            const SizedBox(height: 16),
            // Aucun type de pièce courant (poste neuf, jeu des types vidé le 25/11/2026) : rien ne se délivre, l'écran dit où les créer ; les pièces déjà délivrées restent lisibles.
            if (aucunType)
              const NoteSigh('Aucun type de pièce certifiante : créez-les ou importez leur classeur à « Types de pièces certifiantes » (Configuration). La délivrance part d’un type existant.',
                  key: Key('pieces:aucun-type'), icone: LucideIcons.fileBadge),
            // Le bandeau « L'assurance ne couvre pas les certificats… » est SUPPRIMÉ (Direction, 24/11/2026) : le texte seul, la règle (aucune couverture hors SOS, motif porté par la pièce de caisse) reste.
            if (k.sansPiece > 0) ...[
              const SizedBox(height: 16),
              NoteSigh(
                  '${nombre(k.sansPiece)} pièce(s) sans pièce de caisse liée — délivrées avant que la caisse n’entre dans le circuit. Elles ne sont ni réglées ni impayées : on ne sait pas. Les compter comme encaissées gonflerait la recette d’autant.',
                  icone: LucideIcons.circleHelp),
            ],
            const SizedBox(height: 16),
            OngletsSigh(onglets: [
              OngletDef(id: 'toutes', libelle: 'Toutes les pièces', compte: rows.length, construire: (_) => tableau(rows, false)),
              OngletDef(id: 'clinique', libelle: 'Patients de la clinique', compte: internes.length, construire: (_) => tableau(internes, false)),
              OngletDef(id: 'externes', libelle: 'Patients externes', compte: externes.length, construire: (_) => tableau(externes, false)),
              OngletDef(id: 'archives', libelle: 'Archives', compte: col.archivees.length, construire: (_) => tableau(col.archivees, true)),
            ]),
          ]);
        });
  }
}
