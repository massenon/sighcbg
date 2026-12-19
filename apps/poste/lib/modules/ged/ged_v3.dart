import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../documents/panneau_scan.dart' show PanneauScan;
import '../../documents/service_fichiers.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart' show gestePeutEcran;
import '../m6/flux_commun.dart' show modaleSaisie;
import '../m7/besoins_commun.dart' show ChronologieSigh;
import 'ged_commun.dart';

/// GED — VAGUE 3 (Direction, 06/12/2026, écrans 12 et 13) : ce que la bibliothèque et le workflow ajoutent au port de la maquette.
///
///  * la bibliothèque : RÉDACTION d'un document (titre, catégorie, service, chef de service désigné, droits de lecture par RÔLE lus à la matrice), fichier
///    déposé par le service des scans du poste (famille [docFamilleGed] : PDF, images, Word, Excel ; rangé chez la mère sous un nom normalisé),
///    prévisualisation, « Enregistrer sous » (fenêtre ouverte sur Téléchargements), NOUVELLE VERSION (la précédente conservée, fichier compris),
///    statut en vigueur / en révision / obsolète ;
///  * le workflow : rédaction → visa du CHEF DE SERVICE désigné → approbation de la DIRECTION (geste réservé `valider_ref_direction`) → publication ;
///    renvoi pour correction avec commentaire ; historique horodaté des visas.
///
/// Les règles sont au domaine (`adm_v3.dart`). Une commande interdite est ABSENTE : un geste dont la règle refuse n'est pas proposé.

/// L'écran qui porte les droits de la bibliothèque (les rôles admis à lire un document se choisissent parmi ceux qui l'ouvrent).
const String gedEcranBibliotheque = 'ged-bibliotheque';

/// « Enregistrer sous » : injectable (aucun test n'ouvre une fenêtre système). Rend le chemin écrit, ou `null` si l'agent annule.
class GedFichiers {
  GedFichiers._();
  static Future<String?> Function(String nom, String extension, List<int> octets) enregistrerSous = enregistrerSousNatif;
  static void reinitialiser() => enregistrerSous = enregistrerSousNatif;

  static Future<String?> enregistrerSousNatif(String nom, String extension, List<int> octets) async {
    final File? f = await choisirFichierTelechargement(nom, extension: extension, libelle: 'Document de la bibliothèque');
    if (f == null) return null;
    await f.writeAsBytes(octets, flush: true);
    return f.path;
  }
}

/// Les rôles de la MATRICE qui ouvrent la bibliothèque (identifiant, libellé), triés par libellé. Sans matrice branchée : aucun (le choix se dit indisponible).
List<(String, String)> gedRolesMatrice(ContexteEcran c) {
  final mat = c.donnees?.matrice;
  if (mat == null) return const [];
  final l = [
    for (final r in mat.roles)
      if (!mat.estArchive(r) && mat.peutVoir(r, gedEcranBibliotheque)) (r, mat.libelle(r) ?? r)
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return l;
}

String _libelleRoles(ContexteEcran c, Fiche d) {
  final roles = gedRolesLecture(d);
  if (roles.isEmpty) return 'Tous les profils qui ouvrent la bibliothèque';
  final libelles = {for (final (id, l) in gedRolesMatrice(c)) id: l};
  return [for (final r in roles) libelles[r] ?? r].join(', ');
}

Widget badgeStatutDocument(Fiche d) {
  final s = gedStatutsDocument[gedStatutDocumentCode(d)]!;
  return BadgeSigh(s.$1, ton: tonDe(s.$2));
}

Widget badgeEtapeCircuit(Fiche d) {
  final e = gedEtapeCircuit(d);
  if (e == null) return const Text('—', style: TextStyle(color: JetonsShell.slate400, fontSize: 12));
  final x = gedEtapesCircuit[e]!;
  return BadgeSigh(x.$1, ton: tonDe(x.$2));
}

void _refus(BuildContext ctx, AdmRefus r) => ToastsSigh.afficher(ctx, r.motif, type: TypeToast.erreur, detail: 'Code ${r.code}. ${r.geste}');

/// « Rédiger un document » : la fiche naît en rédaction (v1, en révision), numérotée par la série `ged.documents`.
Future<void> gedRediger(BuildContext ecran) async {
  final c = ContexteEcran.of(ecran);
  final personnel = [
    for (final p in c.magasin.collection('personnel').actives)
      if ('${p['nomComplet'] ?? ''}'.trim().isNotEmpty) '${p['nomComplet']}'.trim()
  ]..sort();
  final roles = gedRolesMatrice(c);
  await modaleSaisie(ecran,
      titre: 'Rédiger un document',
      sousTitre: 'Le document suit le circuit : visa du chef de service, puis approbation de la Direction, avant d’être publié dans la bibliothèque.',
      libelleOk: 'Ouvrir la rédaction',
      icone: LucideIcons.penTool,
      champs: [
        const ChampDef(nom: 'libelle', libelle: 'Titre du document', requis: true, col: ColChamp.plein),
        ChampDef(nom: 'categorie', libelle: 'Catégorie', type: TypeChamp.select, requis: true, options: [for (final x in qualGedCategories) OptionChamp(x.$1, x.$2)]),
        ChampDef(nom: 'service', libelle: 'Service', type: TypeChamp.select, requis: true, options: optionsServices(existants: [for (final p in c.magasin.collection('personnel').actives) p['service']])),
        ChampDef(
            nom: 'chefService',
            libelle: 'Chef de service qui vise',
            type: TypeChamp.select,
            requis: true,
            aide: personnel.isEmpty ? 'Aucun agent au personnel : le visa ne pourra être désigné.' : 'Lui seul pourra viser le document.',
            options: [for (final p in personnel) OptionChamp(p)]),
        ChampDef(
            nom: 'rolesLecture',
            libelle: 'Rôles admis à lire',
            type: TypeChamp.multiselect,
            col: ColChamp.plein,
            aide: roles.isEmpty ? 'La matrice des droits n’est pas lue sur ce poste : le document sera lisible par tout profil qui ouvre la bibliothèque.' : 'Aucun rôle coché : tout profil qui ouvre la bibliothèque.',
            options: [for (final (id, l) in roles) OptionChamp(id, l)]),
      ],
      surValider: (v) {
        final refus = gedRefusRedaction(v);
        if (refus != null) {
          _refus(ecran, refus);
          return false;
        }
        final col = colDocuments(c.magasin);
        final ref = numeroSuivant('ged.documents', date: c.aujourdhui, existants: col.toutes);
        final f = gedNouveauDocument(v, reference: ref, par: acteurNom(c), le: c.aujourdhui);
        final r = col.inserer(f, prefixe: 'GED');
        ToastsSigh.afficher(ecran, 'Rédaction ouverte : $ref.', type: TypeToast.succes, detail: 'Déposer le fichier, puis soumettre au visa du chef de service.', annuler: r.annuler);
        return true;
      });
}

/// « Nouvelle version » : la version en vigueur passe aux versions antérieures, le document repart en rédaction.
Future<void> gedOuvrirNouvelleVersion(BuildContext ecran, Fiche d) async {
  final c = ContexteEcran.of(ecran);
  final motif = await confirmerAvecMotif(ecran,
      titre: 'Ouvrir une nouvelle version ?',
      message: 'La version ${gedVersionCourante(d)} est conservée (fichier compris) ; la version ${gedVersionCourante(d) + 1} repart au visa du chef de service puis à l’approbation de la Direction.',
      libelleOk: 'Ouvrir la version ${gedVersionCourante(d) + 1}');
  if (motif == null || !ecran.mounted) return;
  final refus = gedRefusNouvelleVersion(d, motif: motif);
  if (refus != null) return _refus(ecran, refus);
  final annuler = colDocuments(c.magasin).mettreAJour(d['id'], gedNouvelleVersion(d, motif: motif, par: acteurNom(c), le: c.aujourdhui));
  ToastsSigh.afficher(ecran, 'Version ${gedVersionCourante(d) + 1} ouverte.', type: TypeToast.succes, annuler: annuler);
}

Future<void> gedMarquerObsolete(BuildContext ecran, Fiche d) async {
  final c = ContexteEcran.of(ecran);
  final motif = await confirmerAvecMotif(ecran,
      titre: 'Rendre ce document obsolète ?', message: 'Il reste consultable avec ses versions, mais n’est plus en vigueur.', libelleOk: 'Rendre obsolète', dangereux: true);
  if (motif == null || !ecran.mounted) return;
  final refus = gedRefusObsolete(d, motif: motif);
  if (refus != null) return _refus(ecran, refus);
  final annuler = colDocuments(c.magasin).mettreAJour(d['id'], gedRendreObsolete(d, motif: motif, par: acteurNom(c), le: c.aujourdhui));
  ToastsSigh.afficher(ecran, 'Document rendu obsolète.', type: TypeToast.attention, annuler: annuler);
}

Future<void> gedReglerDroits(BuildContext ecran, Fiche d) async {
  final c = ContexteEcran.of(ecran);
  final roles = gedRolesMatrice(c);
  if (roles.isEmpty) {
    ToastsSigh.afficher(ecran, 'La matrice des droits n’est pas lue sur ce poste.', type: TypeToast.attention, detail: 'Code MATRICE_ABSENTE. Régler les droits depuis un poste rattaché.');
    return;
  }
  await modaleSaisie(ecran,
      titre: 'Droits de lecture — ${d['reference']}',
      sousTitre: 'Les rôles proposés sont ceux que la matrice des droits ouvre à la bibliothèque. Aucun coché : lisible par tous ces profils.',
      libelleOk: 'Enregistrer',
      icone: LucideIcons.shieldCheck,
      initial: {'rolesLecture': gedRolesLecture(d)},
      champs: [
        ChampDef(nom: 'rolesLecture', libelle: 'Rôles admis à lire', type: TypeChamp.multiselect, col: ColChamp.plein, options: [for (final (id, l) in roles) OptionChamp(id, l)]),
      ],
      surValider: (v) {
        final refus = gedRefusModifier(d);
        if (refus != null) {
          _refus(ecran, refus);
          return false;
        }
        final l = [for (final x in (v['rolesLecture'] as List? ?? const [])) '$x'];
        final annuler = colDocuments(c.magasin).mettreAJour(d['id'], {'rolesLecture': l});
        ToastsSigh.afficher(ecran, 'Droits de lecture enregistrés.', type: TypeToast.succes, annuler: annuler);
        return true;
      });
}

/// « Enregistrer sous » le fichier courant (ou une version antérieure) : la lecture passe par le service des scans (empreinte vérifiée, geste journalisé).
Future<void> gedEnregistrerSous(BuildContext ctx, Fiche d, {Map<String, Object?>? version}) async {
  final c = ContexteEcran.of(ctx);
  final scan = version ?? (d['scan'] is Map ? (d['scan'] as Map).cast<String, Object?>() : null);
  if (scan == null) {
    ToastsSigh.afficher(ctx, 'Ce document ne porte aucun fichier.', type: TypeToast.attention, detail: 'Code SANS_PIECE. Déposer le fichier d’abord.');
    return;
  }
  try {
    final o = await ServiceFichiers.de(c.magasin).lire(famille: docFamilleGed, fiche: d, version: version, action: 'Téléchargement d’un scan');
    final nom = '${scan['nomNormalise'] ?? d['reference']}';
    final i = nom.lastIndexOf('.');
    final chemin = await GedFichiers.enregistrerSous(i > 0 ? nom.substring(0, i) : nom, i > 0 ? nom.substring(i + 1) : 'pdf', o);
    if (!ctx.mounted) return;
    if (chemin == null) {
      ToastsSigh.afficher(ctx, 'Enregistrement annulé : rien n’a été écrit.', type: TypeToast.info);
    } else {
      ToastsSigh.afficher(ctx, 'Fichier enregistré.', type: TypeToast.succes, detail: chemin);
    }
  } on DocErreur catch (e) {
    if (ctx.mounted) ToastsSigh.afficher(ctx, e.motif, type: TypeToast.erreur, detail: 'Code ${e.code}. ${e.geste}');
  } catch (e) {
    if (ctx.mounted) ToastsSigh.afficher(ctx, 'Écriture impossible.', type: TypeToast.erreur, detail: '$e');
  }
}

/// Le bloc « vague 3 » du tiroir d'un document : statut, circuit, fichier (dépôt, aperçu, enregistrer sous), versions conservées, visas horodatés.
Widget gedBlocDocument(BuildContext ecran, Fiche d) {
  final c = ContexteEcran.of(ecran);
  final verse = gedVerse(d);
  final versions = gedVersionsAnterieures(d);
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    DescListeSigh([
      ('Statut', badgeStatutDocument(d)),
      ('Version en cours', 'v${gedVersionCourante(d)}'),
      ('Circuit', badgeEtapeCircuit(d)),
      ('Service', '${d['service'] ?? '—'}'),
      ('Chef de service qui vise', '${d['chefService'] ?? '—'}'),
      ('Droits de lecture', _libelleRoles(c, d)),
    ]),
    const SizedBox(height: 12),
    CarteSigh(
        titre: 'Fichier du document',
        actions: [
          if (d['scan'] is Map)
            BoutonSigh(
                libelle: 'Enregistrer sous…',
                icone: LucideIcons.download,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () => gedEnregistrerSous(ecran, d)),
        ],
        child: ServiceFichiers.de(c.magasin).branche || d['scan'] is Map
            ? PanneauScan(famille: docFamilleGed, ficheId: d['id'], peutDeposer: c.droit.editer && !verse && gedStatutDocumentCode(d) == 'en_revision', peutRetirer: false)
            : const NoteSigh('Ce poste n’est relié à aucun dossier de fichiers (la mère n’est pas joignable) : le dépôt et l’aperçu reprennent dès qu’elle répond. Formats admis : PDF, JPEG, PNG, Word (DOCX), Excel (XLSX).',
                ton: TonSigh.attention, icone: LucideIcons.unplug)),
    const SizedBox(height: 12),
    CarteSigh(
        titre: 'Versions conservées (${versions.length})',
        child: versions.isEmpty
            ? const Text('Aucune version antérieure : ce document est à sa première version.', style: TextStyle(color: JetonsShell.slate500, fontSize: 12))
            : MiniTableauSigh(colonnes: [
                ColonneMini('Version', (v) => 'v${v['version']}'),
                ColonneMini('Statut', (v) => gedStatutsDocument['${v['statut']}']?.$1 ?? '—'),
                ColonneMini('Publiée le', (v) => dateDe(v['date'])),
                ColonneMini('Remplacée le', (v) => dateDe(v['remplaceeLe'])),
                ColonneMini('Motif', (v) => '${v['motif'] ?? ''}'),
                ColonneMini('Fichier', (v) => v['scan'] is Map ? 'Conservé' : '—',
                    rendu: (v) => v['scan'] is Map
                        ? BoutonIcone(
                            icone: LucideIcons.download,
                            libelle: 'Enregistrer cette version sous…',
                            onPressed: () => gedEnregistrerSous(ecran, d, version: (v['scan'] as Map).cast<String, Object?>()))
                        : const Text('—')),
              ], lignes: versions.reversed.toList())),
    const SizedBox(height: 12),
    CarteSigh(titre: 'Historique des visas', child: gedChronologieVisas(d)),
  ]);
}

Widget gedChronologieVisas(Fiche d) {
  final visas = gedVisas(d);
  if (visas.isEmpty) return const Text('Aucun visa : document déposé avant le circuit de rédaction.', style: TextStyle(color: JetonsShell.slate500, fontSize: 12));
  return ChronologieSigh([
    for (final v in visas.reversed)
      (
        titre: '${v['decision']} — v${v['version'] ?? 1}',
        detail: '${v['par'] ?? ''}${'${v['commentaire'] ?? ''}'.isEmpty ? '' : ' — « ${v['commentaire']} »'}',
        date: () {
          final t = DateTime.tryParse('${v['le'] ?? ''}');
          return t == null ? '' : '${dateFR(t)} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
        }(),
        ton: '${v['decision']}'.startsWith('Renvoy') ? TonSigh.danger : ('${v['decision']}'.startsWith('Approuv') ? TonSigh.succes : TonSigh.info),
      )
  ]);
}

/// Les gestes de la bibliothèque sur une ligne (absents sans le droit d'écrire ou quand la règle refuse).
List<Widget> gedActionsBibliotheque(BuildContext ecran, Fiche d) {
  final c = ContexteEcran.of(ecran);
  if (!c.droit.editer) return const [];
  return [
    if (gedRefusNouvelleVersion(d, motif: 'x') == null)
      BoutonIcone(icone: LucideIcons.filePlus2, libelle: 'Nouvelle version', onPressed: () => gedOuvrirNouvelleVersion(ecran, d)),
    if (gedRefusModifier(d) == null) BoutonIcone(icone: LucideIcons.shieldCheck, libelle: 'Droits de lecture', onPressed: () => gedReglerDroits(ecran, d)),
    if (gedRefusObsolete(d, motif: 'x') == null) BoutonIcone(icone: LucideIcons.fileX2, libelle: 'Rendre obsolète', onPressed: () => gedMarquerObsolete(ecran, d)),
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Workflow : le circuit de rédaction
// ---------------------------------------------------------------------------------------------------------------------------------------------

bool _direction(ContexteEcran c) => gestePeutEcran(c, gesteValiderRefDirection);

Future<void> _jouer(BuildContext ecran, Fiche d, String geste) async {
  final c = ContexteEcran.of(ecran);
  String? commentaire;
  if (geste == 'renvoyer') {
    commentaire = await confirmerAvecMotif(ecran,
        titre: 'Renvoyer pour correction ?', message: 'Le document revient à son rédacteur avec votre commentaire.', libelleOk: 'Renvoyer', dangereux: true);
    if (commentaire == null || !ecran.mounted) return;
  }
  final refus = gedRefusGeste(d, geste, acteur: acteurNom(c), direction: _direction(c), commentaire: commentaire);
  if (refus != null) return _refus(ecran, refus);
  final annuler = colDocuments(c.magasin).mettreAJour(d['id'], gedGeste(d, geste, par: acteurNom(c), role: c.role, le: c.aujourdhui, commentaire: commentaire));
  final message = switch (geste) {
    'soumettre' => 'Document soumis au visa du chef de service.',
    'viser' => 'Document visé : il passe à l’approbation de la Direction.',
    'approuver' => 'Document approuvé et publié dans la bibliothèque.',
    _ => 'Document renvoyé pour correction.',
  };
  ToastsSigh.afficher(ecran, message, type: geste == 'renvoyer' ? TypeToast.attention : TypeToast.succes, annuler: annuler);
}

/// Le tableau du CIRCUIT DE RÉDACTION (documents en rédaction, au visa, à l'approbation ou renvoyés). Chaque geste n'est proposé qu'à qui peut le faire.
Widget gedTableauCircuit(BuildContext ecran, ContexteEcran c, List<Fiche> actifs) {
  final enCours = [
    for (final d in actifs)
      if (gedEtapeCircuit(d) case final e? when e != 'publie')
        if (gedPeutLire(d, c.role, gestionnaire: c.droit.editer)) d
  ];
  final direction = _direction(c);
  final moi = acteurNom(c);
  bool peut(Fiche d, String g) => gedRefusGeste(d, g, acteur: moi, direction: direction, commentaire: 'x') == null;
  // Aucun document dans le circuit : le tableau ne s'affiche pas (la file de validation de la maquette reste seule, telle qu'elle était).
  if (enCours.isEmpty) return const SizedBox.shrink();
  return TableauSigh(
    titre: 'Circuit de rédaction : visa du chef de service, puis approbation de la Direction',
    lignes: enCours,
    taillePage: 15,
    nomExport: 'ged-circuit',
    messageVide: 'Aucun document en cours de rédaction.',
    colonnes: [
      colonneReference(),
      const ColonneTableau(cle: 'libelle', libelle: 'Document'),
      ColonneTableau(cle: 'version', libelle: 'Version', droite: true, texte: (d) => 'v${gedVersionCourante(d)}'),
      const ColonneTableau(cle: 'service', libelle: 'Service'),
      const ColonneTableau(cle: 'chefService', libelle: 'Chef de service'),
      ColonneTableau(
          cle: 'circuit',
          libelle: 'Étape',
          texte: (d) => gedEtapesCircuit[gedEtapeCircuit(d)]?.$1 ?? '—',
          rendu: (_, d) => badgeEtapeCircuit(d)),
    ],
    actionsLigne: (ctx, d) => [
      BoutonIcone(
          icone: LucideIcons.history,
          libelle: 'Historique des visas',
          onPressed: () => afficherTiroir<void>(ecran, titre: '${d['libelle']}', sousTitre: '${d['reference']} — v${gedVersionCourante(d)}', corps: gedChronologieVisas(d))),
      if (c.droit.editer && peut(d, 'soumettre'))
        BoutonSigh(libelle: 'Soumettre au visa', icone: LucideIcons.send, taille: TailleBouton.sm, onPressed: () => _jouer(ecran, d, 'soumettre')),
      if (peut(d, 'viser')) BoutonSigh(libelle: 'Viser', icone: LucideIcons.stamp, taille: TailleBouton.sm, variante: VarianteBouton.succes, onPressed: () => _jouer(ecran, d, 'viser')),
      if (peut(d, 'approuver'))
        BoutonSigh(libelle: 'Approuver et publier', icone: LucideIcons.badgeCheck, taille: TailleBouton.sm, variante: VarianteBouton.succes, onPressed: () => _jouer(ecran, d, 'approuver')),
      if (peut(d, 'renvoyer')) BoutonIcone(icone: LucideIcons.undo2, libelle: 'Renvoyer pour correction', onPressed: () => _jouer(ecran, d, 'renvoyer')),
    ],
  );
}
