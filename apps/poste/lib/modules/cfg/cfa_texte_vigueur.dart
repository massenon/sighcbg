import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m1/commun_m1.dart' show convertirSaisie, dateFrM1;
import '../m1/pieces.dart' show trameDuType;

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
  return [
    const SizedBox(height: 16),
    DescListeSigh([
      ('Texte en vigueur', texte.isEmpty ? 'Aucun texte : le corps de la pièce se saisit à la délivrance.' : (n == 0 ? 'Version d’origine (graine du logiciel)' : 'Version $n')),
      if (versions.isNotEmpty) ('Historique', [for (final v in versions) 'v${v['version']} depuis le ${dateFrM1(v['dateEffet'])} — ${v['auteur']} — ${v['motif']}'].join('\n')),
    ]),
    if (texte.isNotEmpty) ...[
      const SizedBox(height: 8),
      EditeurTexteRiche(key: Key('cfa:texte-vigueur:lecture:$typeId'), valeur: texte, lectureSeule: true, hauteur: 220, libelle: 'Texte en vigueur'),
    ],
    const SizedBox(height: 8),
    const NoteSigh('Un texte modifié ne change jamais un certificat déjà délivré : le texte est copié, variables rendues, sur la pièce à la délivrance.', icone: LucideIcons.lock),
  ];
}

/// Pose une version du texte en vigueur du type [typeId] (clé du modèle déduite). Rend le refus nommé `code — motif geste`, ou `null` quand la version est écrite.
String? poserVersionTexte(ContexteEcran c, String typeId, {required String corps, required String motif, required String dateEffet, void Function(void Function() annuler, Fiche fiche)? apres}) {
  final m = c.magasin;
  final tr = trameDuType(m, typeId);
  final cle = patCleModele(typeId, tr);
  final col = m.collection(colModelesCertificat);
  final refus = patRefusModeleRiche(trameId: tr, corps: corps, motif: motif, dateEffet: dateEffet, aujourdhui: iso(c.aujourdhui));
  if (refus != null) return '${refus.code} — ${refus.motif} ${refus.geste}';
  final fiche = patFicheModele(cle, col.toutes, corps: corps, motif: motif, dateEffet: dateEffet, par: acteur(c).nom, le: m.horloge().toUtc().toIso8601String());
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
  final ctl = ControleurFormulaire(defs, {'corps': patCorpsPourEditeur(cle, m.collection(colModelesCertificat).actives, jours), 'dateEffet': jours, 'motif': ''});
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
                  final refus = poserVersionTexte(c, typeId, corps: '${s['corps'] ?? ''}', motif: '${s['motif'] ?? ''}', dateEffet: '${s['dateEffet'] ?? ''}', apres: (a, f) {
                    annuler = a;
                    ecrite = f;
                  });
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
