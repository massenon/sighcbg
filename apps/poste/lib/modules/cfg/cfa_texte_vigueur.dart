import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/service_installation.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m1/commun_m1.dart' show convertirSaisie, dateFrM1;
import '../m1/pieces.dart' show trameDuType;
import '../m14/commun_m14.dart' show libelleRole;

/// LE TEXTE EN VIGUEUR D'UN TYPE DE PIÈCE CERTIFIANTE, en éditeur riche avec variables (Direction, 24/11/2026). Même mécanisme que les modèles de texte versionnés : la collection
/// `modelesCertificat`, une version par date d'effet, motif obligatoire, jamais de réécriture (`MODELE_FIGE`), geste réservé `certificat_modeles_regler`. Les variables du texte (jeu FERMÉ,
/// `pat_certificat_variables.dart`) sont rendues à la délivrance ; l'aperçu emploie des valeurs d'exemple FICTIVES.

/// Le geste réservé [geste] dans la matrice en force du poste.
bool peutGesteCertificat(ContexteEcran c, String geste) {
  final mat = c.donnees?.matrice;
  return DroitsGestes(fiches: c.magasin.collection('rbac').actives, estArchive: mat?.estArchive, ecranActif: mat?.ecranActif).peut(c.role, geste);
}

/// Régler le texte en vigueur : le droit d'écrire l'écran ET le geste `certificat_modeles_regler`.
bool peutReglerTexteVigueur(ContexteEcran c) => c.droit.editer && peutGesteCertificat(c, gesteCertificatModelesRegler);

/// Le jeu fermé des variables, tel que le sélecteur de l'éditeur le propose (défini au domaine).
List<VariableInsertable> variablesInsertables() => [for (final v in patVariablesCertificat) VariableInsertable(v.cle, v.libelle, v.groupe, insere: v.insere, exemple: v.exemple)];

/// La clé sous laquelle les versions du texte du type [typeId] sont rangées.
String cleTexteType(Magasin m, String typeId) => patCleModele(typeId, trameDuType(m, typeId));

/// Le texte de [json] avec les valeurs d'EXEMPLE (fictives) à la place des variables : l'aperçu de l'éditeur.
String apercuAvecExemples(String json) => patRendreVariables(json, patExemplesVariables()).json;

/// Le texte en vigueur du type [typeId] à [date] et son historique, en lecture seule : version, date d'effet, auteur, motif.
List<Widget> detailTexteVigueur(ContexteEcran c, String typeId) {
  final m = c.magasin;
  final cle = cleTexteType(m, typeId);
  final versions = m.collection(colModelesCertificat).actives.where((v) => '${v['trame']}' == cle).toList()..sort((a, b) => '${b['dateEffet']}'.compareTo('${a['dateEffet']}'));
  final jour = iso(c.aujourdhui);
  final n = patVersionModele(cle, versions, jour);
  final texte = patCorpsPourEditeur(cle, versions, jour);
  final enVigueur = patModeleEnVigueur(cle, versions, jour);
  // Le modèle proposé (graine du 10/12/2026) d'un type encore SANS texte : montré, jamais appliqué tant qu'il n'est pas adopté (« Adopter les modèles proposés »).
  final type = m.collection('typesPiece').parId(typeId);
  final propose = texte.isEmpty && type != null ? patModeleProposePour(type) : null;
  return [
    const SizedBox(height: 16),
    DescListeSigh([
      ('Texte en vigueur', texte.isEmpty ? 'Aucun texte : le corps de la pièce se saisit à la délivrance.' : (n == 0 ? 'Version d’origine (graine du logiciel)' : 'Version $n')),
      if (enVigueur != null && enVigueur['aValider'] == true) ('Statut du texte', '${enVigueur['motifAValider'] ?? 'À valider'}'),
      if (enVigueur != null && enVigueur['aValider'] != true && '${enVigueur['valideLe'] ?? ''}'.isNotEmpty) ('Statut du texte', mentionValidation(enVigueur)),
      if (versions.isNotEmpty) ('Historique', [for (final v in versions) 'v${v['version']} depuis le ${dateFrM1(v['dateEffet'])} — ${v['auteur']} — ${v['motif']}'].join('\n')),
    ]),
    if (enVigueur != null && enVigueur['aValider'] == true) ...[
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        BadgeSigh('${enVigueur['motifAValider'] ?? 'À valider'}', key: Key('cfa:texte-vigueur:a-valider:$typeId'), ton: TonSigh.attention),
        if (peutContresignerTexte(c, enVigueur))
          Builder(
              builder: (ctx) => BoutonSigh(
                  key: Key('cfa:texte-vigueur:contresigner:$typeId'),
                  libelle: 'Contresigner le texte',
                  icone: LucideIcons.badgeCheck,
                  variante: VarianteBouton.secondaire,
                  taille: TailleBouton.sm,
                  onPressed: () => contresignerTexte(ctx, c, enVigueur))),
      ]),
    ],
    if (texte.isNotEmpty) ...[
      const SizedBox(height: 8),
      EditeurTexteRiche(key: Key('cfa:texte-vigueur:lecture:$typeId'), valeur: texte, lectureSeule: true, hauteur: 220, libelle: 'Texte en vigueur'),
    ],
    if (propose != null) ...[
      const SizedBox(height: 8),
      NoteSigh('Modèle proposé disponible (« ${propose.titre} ») : ${patMentionModelePropose(valideurTextes(c)).replaceFirst('Modèle', 'modèle')}. Il ne s’applique qu’une fois adopté (« Adopter les modèles proposés », ou « Texte en vigueur » qui l’ouvre prérempli).',
          key: Key('cfa:texte-vigueur:propose:$typeId'), ton: TonSigh.attention, icone: LucideIcons.info),
      const SizedBox(height: 8),
      EditeurTexteRiche(key: Key('cfa:texte-vigueur:propose-lecture:$typeId'), valeur: propose.corps, lectureSeule: true, hauteur: 220, libelle: 'Modèle proposé'),
    ],
    const SizedBox(height: 8),
    const NoteSigh('Un texte modifié ne change jamais un certificat déjà délivré : le texte est copié, variables rendues, sur la pièce à la délivrance.', icone: LucideIcons.lock),
  ];
}

/// Pose une version du texte en vigueur du type [typeId] (clé du modèle déduite). Rend le refus nommé `code — motif geste`, ou `null` quand la version est écrite.
String? poserVersionTexte(ContexteEcran c, String typeId,
    {required String corps, required String motif, required String dateEffet, void Function(void Function() annuler, Fiche fiche)? apres, Map<String, Object?> marques = const {}}) {
  final m = c.magasin;
  final tr = trameDuType(m, typeId);
  final cle = patCleModele(typeId, tr);
  final col = m.collection(colModelesCertificat);
  final refus = patRefusModeleRiche(trameId: tr, corps: corps, motif: motif, dateEffet: dateEffet, aujourdhui: iso(c.aujourdhui));
  if (refus != null) return '${refus.code} — ${refus.motif} ${refus.geste}';
  // [marques] : la mention « à valider » d'un modèle proposé adopté tel quel (10/12/2026), portée par la version.
  final fiche = {...patFicheModele(cle, col.toutes, corps: corps, motif: motif, dateEffet: dateEffet, par: acteur(c).nom, le: m.horloge().toUtc().toIso8601String()), ...marques};
  final r = col.inserer(fiche, prefixe: 'MCE');
  apres?.call(r.annuler, fiche);
  return null;
}

/// « Texte en vigueur » : poser une NOUVELLE VERSION datée du texte du type [type], dans l'éditeur riche (variables insérables, aperçu avec valeurs d'exemple fictives). Motif obligatoire, date
/// d'effet aujourd'hui ou future ; aucun certificat délivré n'est modifié. Le geste est relu au moment d'agir ; refus nommé sinon.
void ouvrirTexteVigueur(BuildContext ctx, ContexteEcran c, Fiche type) {
  void refuser(String detail) => ToastsSigh.afficher(ctx, 'Texte refusé.', type: TypeToast.erreur, detail: detail, duree: const Duration(seconds: 10));
  final typeId = '${type['id']}';
  if (!peutReglerTexteVigueur(c)) {
    refuser('GESTE_RESERVE — Régler le texte en vigueur des certificats est réservé. Ce droit s’attribue au rôle à la fiche de droits (« Régler les modèles de texte des certificats »).');
    return;
  }
  final m = c.magasin;
  final jours = iso(c.aujourdhui);
  final cle = cleTexteType(m, typeId);
  final defs = <ChampDef>[
    ChampDef(
        nom: 'corps',
        libelle: 'Texte en vigueur',
        type: TypeChamp.texteRiche,
        lignes: 8,
        col: ColChamp.plein,
        requis: true,
        variables: variablesInsertables(),
        aide: 'Insérer une variable avec le bouton de la barre d’outils : elle est remplacée par la valeur réelle à la délivrance. Le texte ne s’applique qu’aux certificats délivrés à partir de la date d’effet.'),
    const ChampDef(nom: 'dateEffet', libelle: 'Date d’effet', type: TypeChamp.date, requis: true, aide: 'Aujourd’hui ou une date future.'),
    const ChampDef(nom: 'motif', libelle: 'Motif de la modification', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein, requis: true),
  ];
  // Un type SANS texte s'ouvre sur son modèle proposé (graine du 10/12/2026), s'il en a un : enregistré tel quel, il garde la mention « à valider par » le rôle qui contresigne.
  final enBase = patCorpsPourEditeur(cle, m.collection(colModelesCertificat).actives, jours);
  final propose = enBase.isEmpty ? patModeleProposePour(type) : null;
  final ctl = ControleurFormulaire(defs, {'corps': propose?.corps ?? enBase, 'dateEffet': jours, 'motif': propose == null ? '' : patMotifModelePropose(valideurTextes(c))});
  afficherModale<void>(ctx,
      titre: 'Texte en vigueur — ${type['libelle']}',
      sousTitre: 'Nouvelle version datée : l’ancienne est conservée, aucun certificat délivré n’est modifié.',
      taille: TailleModale.lg,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        FormulaireSigh(controleur: ctl),
        const SizedBox(height: 16),
        ListenableBuilder(
            listenable: ctl,
            builder: (_, __) {
              final corps = '${ctl['corps'] ?? ''}';
              if (texteRicheVide(corps)) return const SizedBox.shrink();
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const NoteSigh('Aperçu avec des valeurs d’EXEMPLE fictives : à la délivrance, chaque variable prend la valeur réelle du dossier, du signataire et de la clinique.', icone: LucideIcons.eye),
                const SizedBox(height: 8),
                EditeurTexteRiche(key: const Key('cfa:texte-vigueur:apercu'), valeur: apercuAvecExemples(corps), lectureSeule: true, hauteur: 220, libelle: 'Aperçu'),
              ]);
            }),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('cfa:texte-vigueur:enregistrer'),
                libelle: 'Enregistrer la version',
                icone: LucideIcons.save,
                onPressed: () {
                  final brut = ctl.valider();
                  if (brut == null) {
                    ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  final s = convertirSaisie(defs, brut);
                  if (!peutReglerTexteVigueur(c)) {
                    refuser('GESTE_RESERVE — Le droit a été retiré à ce rôle. Demander à la Direction de le rétablir (fiche de droits).');
                    return;
                  }
                  late Fiche ecrite;
                  late void Function() annuler;
                  final corps = '${s['corps'] ?? ''}';
                  final refus = poserVersionTexte(c, typeId, corps: corps, motif: '${s['motif'] ?? ''}', dateEffet: '${s['dateEffet'] ?? ''}', apres: (a, f) {
                    annuler = a;
                    ecrite = f;
                  }, marques: propose != null && patTexteBrutRiche(corps).trim() == patTexteBrutRiche(propose.corps).trim() ? marquesModelePropose(c, propose) : const {});
                  if (refus != null) {
                    refuser(refus);
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, 'Version ${ecrite['version']} du texte enregistrée.',
                      type: TypeToast.succes,
                      detail: 'En vigueur à partir du ${dateFrM1(ecrite['dateEffet'])}. Les certificats déjà délivrés ne changent pas.',
                      annuler: annuler,
                      messageAnnulation: 'Version archivée.');
                }),
          ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LES MODÈLES PROPOSÉS (Direction, 10/12/2026) : treize textes de la graine du domaine (`patGraineModelesTexte`), adoptés par défaut, à contresigner par le détenteur du geste `certificat_textes_contresigner` (le Directeur Médical
// à l'origine, décision du 10/12/2026 ; l'administrateur garde ce droit)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// QUI CONTRESIGNE, dit en clair : les LIBELLÉS AFFICHÉS (`roles.libellesAffiches`, sinon la matrice) des rôles qui détiennent le geste de contresignature, administrateur à part (il
/// garde ce droit par la règle commune des mentions). Liste DÉRIVÉE du droit, jamais écrite : à l'origine « Directeur Médical ». Personne : le libellé d'origine du domaine.
String valideurTextes(ContexteEcran c) {
  final mat = c.donnees?.matrice;
  final gestes = DroitsGestes(fiches: c.magasin.collection('rbac').actives, estArchive: mat?.estArchive, ecranActif: mat?.ecranActif);
  final candidats = {...?gesteReserve(gesteCertificatTextesContresigner)?.rolesDefaut, for (final f in c.magasin.collection('rbac').actives) '${f['role'] ?? ''}'}..remove('');
  final libelles = [
    for (final r in gestes.rolesAvec(gesteCertificatTextesContresigner, candidats))
      if (r != posteAdministrateur) libelleRole(c.magasin, r)
  ];
  return libelles.isEmpty ? patValideurModeleDefaut : libelles.join(' ou le ');
}

/// Les marques d'une version qui reprend un modèle proposé tel quel : « à valider par » le rôle qui contresigne, et l'identifiant du modèle.
Map<String, Object?> marquesModelePropose(ContexteEcran c, PatModeleTexteCertificat modele) =>
    {'aValider': true, 'motifAValider': patMentionModelePropose(valideurTextes(c)), 'modelePropose': modele.id};

/// Le plan de semis des modèles proposés sur les types ACTIFS du poste (aucune écriture).
List<PatSemisModele> planModelesProposes(ContexteEcran c) => patPlanSemisModeles(c.magasin.collection('typesPiece').actives, c.magasin.collection(colModelesCertificat).toutes,
    jour: iso(c.aujourdhui), par: '$patAuteurModelePropose (${acteur(c).nom})', le: c.magasin.horloge().toUtc().toIso8601String(), valideur: valideurTextes(c));

/// « Adopter les modèles proposés (à valider) » : une version datée du jour pour chaque type SANS texte qui correspond à un modèle ; rien n'est écrasé. Geste réservé
/// `certificat_modeles_regler`, relu au moment d'agir ; une confirmation d'abord, journalisé, annulable.
Future<void> adopterModelesProposes(BuildContext ctx, ContexteEcran c) async {
  if (!peutReglerTexteVigueur(c)) {
    ToastsSigh.afficher(ctx, 'Adoption refusée.',
        type: TypeToast.erreur, detail: 'GESTE_RESERVE — Régler le texte en vigueur des certificats est réservé (« Régler les modèles de texte des certificats »).', duree: const Duration(seconds: 10));
    return;
  }
  final plan = planModelesProposes(c);
  final ecrits = [for (final x in plan) if (x.fiche != null) x];
  final gardes = [for (final x in plan) if (x.fiche == null) '« ${x.libelle} » : ${x.raison}'];
  if (ecrits.isEmpty) {
    ToastsSigh.afficher(ctx, 'Aucun modèle à adopter.', type: TypeToast.attention, detail: gardes.isEmpty ? 'Aucun type de pièce ne correspond à un modèle proposé.' : '${gardes.join(' ; ')}.', duree: const Duration(seconds: 10));
    return;
  }
  final ok = await confirmerSigh(ctx,
      titre: 'Adopter ${ecrits.length} modèle(s) proposé(s) ?',
      message:
          '${ecrits.map((x) => '« ${x.libelle} »').join(', ')} reçoivent leur texte en vigueur, daté d’aujourd’hui, avec la mention « ${patMentionModelePropose(valideurTextes(c))} ». Aucun certificat déjà délivré ne change.${gardes.isEmpty ? '' : ' Laissés tels quels : ${gardes.join(' ; ')}.'}',
      libelleOk: 'Adopter');
  if (!ok || !ctx.mounted) return;
  final col = c.magasin.collection(colModelesCertificat);
  final annulations = [for (final x in ecrits) col.inserer(x.fiche!, prefixe: 'MCE').annuler];
  c.magasin.journaliser('Adoption des modèles de texte proposés', 'CFG', colModelesCertificat, '${ecrits.length} type(s)', null, {for (final x in ecrits) x.typeId: x.modele.id});
  ToastsSigh.afficher(ctx, '${ecrits.length} modèle(s) adopté(s), à contresigner par le ${valideurTextes(c)}.',
      type: TypeToast.succes,
      annuler: () {
        for (final a in annulations) {
          a();
        }
      },
      messageAnnulation: 'Versions archivées.',
      duree: const Duration(seconds: 10));
}

/// La contresignature d'un texte « à valider » (décision du 10/12/2026) : le GESTE réservé `certificat_textes_contresigner` (origine : le Directeur Médical, réglable par la fiche de
/// rôle), ou l'administrateur, qui garde ce droit (règle commune des mentions, `refusValidationMention`) ; jamais sur un poste rattaché.
bool peutContresignerTexte(ContexteEcran c, Fiche version) {
  if (version['aValider'] != true) return false;
  final rattache = ServiceInstallation.de(c.magasin).rattache;
  if (rattache) return false;
  final admin = refusValidationMention(posteRattache: false, role: c.role, libelleRole: '', professionnels: const []) == null;
  return admin || peutGesteCertificat(c, gesteCertificatTextesContresigner);
}

/// « Contresigner le texte » : tracé (nom, rôle, date, motif facultatif) ; la mention devient « Validé par NOM (RÔLE) le … ». Le texte, lui, ne change pas (version figée).
Future<void> contresignerTexte(BuildContext ctx, ContexteEcran c, Fiche version) async {
  final motif = await confirmerAvecMotif(ctx,
      titre: 'Contresigner ce texte en vigueur ?',
      message: 'La contresignature est tracée (nom, rôle et date) ; la mention devient « Validé par ${acteur(c).nom} (${libelleRole(c.magasin, c.role)}) le … ». Motif facultatif.',
      libelleOk: 'Contresigner',
      motifObligatoire: false,
      motifFacultatif: true);
  if (motif == null || !ctx.mounted) return;
  if (!peutContresignerTexte(c, version)) {
    ToastsSigh.afficher(ctx, 'Contresignature refusée.', type: TypeToast.erreur, detail: 'VALIDATION_ROLE_NON_HABILITE — Ce texte se contresigne par le ${valideurTextes(c)} ou par l’administrateur (geste « Contresigner le texte en vigueur d’une pièce certifiante », fiche de droits).');
    return;
  }
  final annuler = c.magasin.collection(colModelesCertificat).mettreAJour(version['id'], {
    'aValider': false,
    'valideLe': c.aujourdhui.toUtc().toIso8601String(),
    'validePar': acteur(c).nom,
    'valideRole': c.role,
    'valideRoleLibelle': libelleRole(c.magasin, c.role),
    if (motif.trim().isNotEmpty) 'motifValidation': motif.trim(),
  });
  ToastsSigh.afficher(ctx, 'Texte contresigné.', type: TypeToast.succes, annuler: annuler);
}
