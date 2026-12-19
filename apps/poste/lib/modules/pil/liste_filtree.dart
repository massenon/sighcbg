import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_parametres.dart' show serviceParametres;
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'filtres_tableau_bord.dart';

/// UNE LISTE SOUS LE BANDEAU DE FILTRES AVANCÉS DU KIT (lot 1 des écrans, Direction, 08/12/2026 : exigences E1 à E4 de `docs/suivi/LOTS-ECRANS-2026-12-08.md`).
///
/// Le bandeau est celui de [FiltresTableauBord] (période prédéfinie ou libre, axes propres à l'écran, « Réinitialiser les filtres », « Exporter » et « Imprimer »,
/// ces deux gestes réservés absents sans le droit) ; le tableau est celui du kit (recherche texte, filtres rapides, tri, pagination, compteur « sur N
/// enregistrements », export des colonnes). Les cartes d'indicateurs (quatre au plus) et ce que l'export du bandeau sort viennent des lignes RETENUES.
/// Rien n'est calculé ici : les lignes, leurs valeurs et leurs refus viennent du domaine.
class ListeFiltreeSigh extends StatelessWidget {
  const ListeFiltreeSigh({
    super.key,
    required this.nom,
    required this.titre,
    required this.ecoute,
    required this.lignes,
    required this.colonnes,
    required this.resume,
    this.champDate,
    this.axes,
    this.champsAxes = const [],
    this.retenir,
    this.kpis,
    this.avant,
    this.actionsLigne,
    this.alClicLigne,
    this.messageVide = 'Aucun enregistrement.',
    this.titreTableau,
    this.triInitial,
    this.sensInitial = 'desc',
    this.periode = true,
    this.filtresRapides = const [],
    this.collectionArchivage,
    this.archivage,
  });

  /// La collection dont la SÉLECTION s'archive (RG-14 : archivage logique, annulable), comme la ligne ; `null` pour un écran en lecture seule.
  final CollectionMagasin? collectionArchivage;

  /// L'archivage de la sélection quand les lignes ne sont pas toutes des fiches de [collectionArchivage] (une liste qui lit plusieurs registres) : garde, fiche et
  /// écriture propres à l'écran. Il l'emporte sur [collectionArchivage].
  final ArchivageLot? archivage;

  final String nom;
  final String titre;
  final Listenable ecoute;
  final List<Fiche> Function(ContexteEcran c) lignes;
  final List<ColonneTableau> colonnes;

  /// Le libellé d'une ligne dans l'export et l'impression du bandeau.
  final String Function(Fiche r) resume;

  /// Le champ daté que la période borne (`null` : la période n'est pas offerte).
  final String? champDate;
  final List<ChampDef?> Function(ContexteEcran c)? axes;

  /// Les axes qui se comparent tels quels au champ de même nom de la ligne.
  final List<String> champsAxes;

  /// Un filtre propre à l'écran, joué après la période et les axes de [champsAxes].
  final bool Function(Fiche r, FiltreTb f)? retenir;
  final List<KpiSigh> Function(List<Fiche> retenues)? kpis;
  final Widget Function(BuildContext context, List<Fiche> retenues)? avant;
  final List<Widget> Function(BuildContext context, Fiche r)? actionsLigne;
  final void Function(BuildContext context, Fiche r)? alClicLigne;
  final String messageVide;
  final String? titreTableau;
  final String? triInitial;
  final String sensInitial;
  final bool periode;
  final List<FiltreTableau> filtresRapides;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return FiltresTableauBord(
      nom: nom,
      titre: titre,
      ecoute: ecoute,
      periode: periode && champDate != null,
      axes: axes,
      construire: (ctx, fl, sortie) {
        final retenues = [
          for (final r in lignes(c))
            if ((champDate == null || fl.dansPeriode(r[champDate])) && champsAxes.every((a) => fl.egal(a, r[a])) && (retenir?.call(r, fl) ?? true)) r
        ];
        final k = kpis?.call(retenues);
        for (final r in retenues) {
          sortie.ligne('Ligne', resume(r), '');
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (k != null && k.isNotEmpty) ...[KpiGrilleSigh(kpis: sortie.kpis(k)), const SizedBox(height: 16)],
          if (avant != null) ...[avant!(ctx, retenues), const SizedBox(height: 16)],
          TableauSigh(
            key: Key('liste:$nom'),
            titre: titreTableau,
            colonnes: colonnes,
            lignes: retenues,
            filtres: filtresRapides,
            archivage: archivage ?? (collectionArchivage == null ? null : ArchivageLot(collection: collectionArchivage, droit: c.droit.annuler)),
            nomExport: nom,
            proposerImport: false,
            messageVide: messageVide,
            triInitial: triInitial,
            sensInitial: sensInitial,
            actionsLigne: actionsLigne,
            alClicLigne: alClicLigne == null ? null : (r) => alClicLigne!(ctx, r),
          ),
        ]);
      },
    );
  }
}

/// « Archiver » une fiche (RG-14 : jamais de suppression ; archivage logique, annulable). ABSENT sans le droit d'annuler.
List<Widget> boutonArchiverSigh(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche r, {String? cle}) {
  if (!c.droit.annuler || c.archivageFerme) return const [];
  return [BoutonIcone(
      key: Key('${cle ?? col.nom}:archiver:${r['id']}'),
      icone: LucideIcons.archive,
      libelle: 'Archiver',
      onPressed: () async {
        final ok = await confirmerSigh(ctx,
            titre: 'Archiver cet enregistrement ?',
            message: 'Archivage logique : la fiche reste consultable et l’opération est annulable. Rien n’est supprimé.',
            libelleOk: 'Archiver',
            dangereux: true);
        if (!ok || !ctx.mounted) return;
        final annuler = col.archiver(r['id']);
        ToastsSigh.afficher(ctx, 'Enregistrement archivé.', type: TypeToast.succes, annuler: annuler);
      })];
}

/// Un refus nommé du domaine, dit en toast (code, motif, geste).
void direRefus(BuildContext ctx, String code, String motif, String geste) =>
    ToastsSigh.afficher(ctx, motif, type: TypeToast.erreur, detail: '$geste ($code)', duree: const Duration(seconds: 8));

/// Une mention « à valider », écrite en petit (E2, E6).
class MentionAValider extends StatelessWidget {
  const MentionAValider(this.texte, {super.key});
  final String texte;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(texte, key: const Key('mention:a-valider'), style: const TextStyle(fontSize: 11, color: JetonsShell.slate500)));
}

/// LA MENTION D'UNE VALEUR ADOPTÉE (L1, Direction, 09/12/2026, complément) : lue de l'état de validation des paramètres [cles] (`mentionParametresAdoptes`, domaine) —
/// « adopté par la Direction le …, à contresigner par … » tant que la contresignature manque, « Validé par `nom` (`rôle`) le JJ/MM/AAAA. » dès qu'elle est recueillie
/// (ou que l'administrateur a validé). [objet] précède la mention (« Grille de tri : … »). Jamais un texte fixe.
class MentionAdoptee extends StatelessWidget {
  const MentionAdoptee(this.objet, this.cles, {super.key});
  final String objet;
  final List<String> cles;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final service = serviceParametres(m, auteur: () => c.agent.nom);
    final mention = mentionParametresAdoptes(cles,
        versions: service.versions,
        validations: m.collection(colValidationsParametres).toutes,
        date: parametreDateIso(c.aujourdhui),
        definition: definitionDeParametre);
    return MentionAValider(mention.isEmpty ? objet : '$objet : ${mention.substring(0, 1).toLowerCase()}${mention.substring(1)}');
  }
}

/// IMPRIMER UN ÉTAT (relève, fiche de 24 h) : la pièce A4 du kit, aperçu puis « Enregistrer sous » (Téléchargements), signée du NOM de l'agent qui imprime. Geste
/// réservé « imprimer depuis un tableau » : refusé, la commande qui l'appelle est absente ([peutImprimerTableau]).
Future<void> imprimerEtatSigh(BuildContext ctx,
    {required String titre, String? sousTitre, required List<ColonneEtat> colonnes, required List<Fiche> lignes, List<(String, String)> filtres = const []}) {
  final c = ContexteEcran.capturer(ctx);
  final maintenant = c?.aujourdhui ?? DateTime.now();
  final nom = c == null || c.agent.nom.isEmpty ? 'Utilisateur' : c.agent.nom;
  return afficherApercu(
      ctx,
      PieceA4(
        titre: titre,
        sousTitre: sousTitre,
        reference: PieceA4.reference_(maintenant, ImpressionPoste.prochainNumero()),
        utilisateur: nom,
        edite: maintenant,
        filtres: filtres,
        blocs: [BlocTableau(TableauEtat(colonnes: colonnes, lignes: lignes))],
        signatures: [Signature('Établi par', nom: nom, nomFige: true)],
      ));
}

/// IMPRIMER LA PIÈCE D'UNE LIGNE (suite du lot 1, 08/12/2026) : la fiche A4 du kit (aperçu puis « Enregistrer sous », Téléchargements), ses rubriques en lignes « libellé :
/// valeur », signée du NOM de [signataire] (à défaut l'agent qui imprime) sous l'intitulé [qualite] — jamais « DAF ».
/// [riches] (libellé de rubrique → document Delta, RD-N76 du 09/12/2026) : une rubrique dont le document est rédigé à l'éditeur riche s'imprime mise en forme, sous son libellé ;
/// sans document (fiche d'avant l'éditeur riche), son texte brut comme avant.
Future<void> imprimerFicheSigh(BuildContext ctx,
    {required String titre,
    String? sousTitre,
    required List<(String, Object?)> rubriques,
    String qualite = 'Établi par',
    String? signataire,
    List<String> suite = const [],
    Map<String, Object?> riches = const {}}) {
  final c = ContexteEcran.capturer(ctx);
  final maintenant = c?.aujourdhui ?? DateTime.now();
  final agent = c == null || c.agent.nom.isEmpty ? 'Utilisateur' : c.agent.nom;
  final nom = (signataire ?? '').trim().isEmpty ? agent : signataire!.trim();
  return afficherApercu(
      ctx,
      PieceA4(
        titre: titre,
        sousTitre: sousTitre,
        reference: PieceA4.reference_(maintenant, ImpressionPoste.prochainNumero()),
        utilisateur: agent,
        edite: maintenant,
        blocs: [
          for (final r in rubriques)
            if ('${riches[r.$1] ?? ''}' case final d when d.trim().isNotEmpty && !texteRicheVide(d)) ...[BlocTexte('${r.$1} :', gras: true), BlocRiche(texteRicheLignes(d))]
            else if ('${r.$2 ?? ''}'.trim().isNotEmpty) BlocTexte('${r.$1} : ${r.$2}'),
          for (final s in suite) BlocTexte(s),
        ],
        signatures: [Signature(qualite, nom: nom, nomFige: true)],
      ));
}

/// UNE NOTIFICATION SANS NOM (F5, Direction, 09/12/2026 ; exigence E8) : le nombre seul (« 1 … ») et « Voir » qui ouvre [ecran] ; ni patient ni agent. Le texte est contrôlé
/// par le domaine ([notifRefusNominative]) contre les noms de [fiche] : s'il en nommait un, le détail est retiré plutôt que d'envoyer un nom.
void notifierSansNom(ContexteEcran c,
    {required String type,
    required String poste,
    required String singulier,
    required String pluriel,
    required String ecran,
    String detail = '',
    String reference = '',
    Map<String, Object?> fiche = const {},
    String priorite = 'normale',
    (String, String)? filtre}) {
  // « Voir » ouvre l'écran FILTRÉ sur l'objet (relecture des manuels, 09/12/2026) : le filtre donné, sinon la fiche elle-même par son identifiant ([FiltreDeLien.fiche]).
  final lien = filtre ?? ('${fiche['id'] ?? ''}'.isEmpty ? null : (FiltreDeLien.fiche, '${fiche['id']}'));
  final n = <String, Object?>{
    if (lien != null) 'filtreLien': {'nom': lien.$1, 'valeur': lien.$2},
    'type': type,
    'poste': poste,
    'destinataire': null,
    'libelle': notifCompte(1, singulier, pluriel),
    'detail': detail,
    'priorite': priorite,
    'reference': reference,
    'ecran': ecran,
    'lue': false,
    'creeLe': c.aujourdhui.toIso8601String(),
    'statut': 'actif',
  };
  if (notifRefusNominative(n, notifNomsDe(fiche)) != null) n['detail'] = '« Voir » ouvre l’écran.';
  c.magasin.collection('notifications').inserer(n, prefixe: 'NOT');
}

/// La valeur ENTIÈRE en vigueur d'un paramètre daté au [jour] : la version réglée, bornée par la définition ; illisible ou hors bornes, la graine de la définition.
int reglageEntierPoste(Magasin m, String cle, DateTime jour) {
  final d = definitionDeParametre(cle)!;
  final v = int.tryParse('${reglageTexteA(m.collection(parCollectionParametres).toutes, cle, iso(jour)) ?? ''}'.trim());
  final hors = v == null || (d.min != null && v < d.min!) || (d.max != null && v > d.max!);
  return hors ? (d.defaut as num).toInt() : v;
}

/// Les options d'une liste (code, libellé).
List<OptionChamp> optionsCodes(List<({String code, String libelle})> l) => [for (final x in l) OptionChamp(x.code, x.libelle)];
