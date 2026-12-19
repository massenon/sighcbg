import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/donnees_navigation.dart' show DonneesNavigation;
import '../../core/jetons_shell.dart';
import '../../donnees/certificats_poste.dart' show CertificatsPoste;
import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m1/commun_m1.dart' show dateFrM1;
import '../m1/pieces.dart' show EcranPieces, typesPiece;
import 'cfa_commun.dart';
import 'cfg_groupe_taxe.dart';
import 'cfa_texte_vigueur.dart';
import 'cft_tarifs.dart' show ouvrirHistoriquePrix, ouvrirPrixPrestation;

/// Un acte de la GRILLE par son code (`D.tarif(code)`), au prix du RÉFÉRENTIEL en vigueur à [date] (PRD-TARIFS, lot T6).
Fiche? _tarif(Magasin m, Object? code, DateTime date) => TarifsPoste.entreeGrille(m, code, aujourdhui: date, ouCode: true);

// =============================================================================================================================================
// cfg-types-piece
// =============================================================================================================================================

/// `cfg-types-piece` — « Types de pièces certifiantes » : les pièces que la clinique délivre, chacune avec son sigle de référence et sa direction émettrice (numérotation
/// « SIGLE n°/n°/CBG/direction/année »). Les types sont des DONNÉES de la collection `typesPiece` : le jeu livré n'en porte plus aucun (Direction, 25/11/2026) ; ils se créent ici ou se
/// rechargent par « Importer » (classeur `docs/donnees-livrees/types-pieces-certifiantes.xlsx`). Un sigle porté par deux pièces est SIGNALÉ (collision), jamais renuméroté d'office : les
/// registres papier en dépendent.
class EcranTypesPiece extends StatelessWidget with EcranMaquette {
  const EcranTypesPiece({super.key});
  @override
  String get titre => 'Types de pièces certifiantes';

  /// « Importer » : le classeur des types et de leurs textes (jeu `types-piece`), ABSENT sans le droit d'importer (celui de l'écran du jeu, dérivé de cet écran).
  @override
  List<Widget> actionsEntete(BuildContext context) => [...actionsImporter(context, 'types-piece')];
  @override
  String get description => 'Les certificats et attestations que la clinique délivre.';
  @override
  String get regle =>
      'Chaque pièce porte son sigle de référence et sa direction émettrice ; toutes s’impriment sous l’en-tête officiel unifié. Les certificats ne sont couverts par aucune assurance à l’exception de SOS — la grille tarifaire le porte en toutes lettres.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('typesPiece');
    final catalogue = c.magasin.collection('versionsTarif');
    final pieces = c.magasin.collection('pieces');
    return ListenableBuilder(
        listenable: Listenable.merge([col, catalogue, pieces, c.magasin.collection('rbac'), c.magasin.collection(colModelesCertificat)]),
        builder: (ctx, _) {
          final rows = col.actives;
          // Les MODÈLES PROPOSÉS (10/12/2026) encore à adopter : un type sans texte qui correspond à l'un des treize modèles de la graine.
          final aAdopter = peutReglerTexteVigueur(c) ? planModelesProposes(c).where((x) => x.fiche != null).length : 0;
          // Un sigle est en COLLISION quand plusieurs pièces actives le portent : l'état se CALCULE à chaque affichage (modifier un sigle le retire de lui-même), il n'est plus un drapeau stocké.
          final enCollision = cfaSiglesEnCollision(rows);
          final collisions = rows.where((r) => enCollision.containsKey(cfaSigle(r['sigle']))).length;
          // Le texte en vigueur saisi à la CRÉATION d'un type : posé par `fiche` (qui lit la saisie), écrit comme première version par `apres` (qui lit la fiche créée). Le texte n'est jamais gardé sur le type.
          String? texteInitial;
          // Le texte changé à la MODIFICATION d'un type, contrôlé par `avant`, écrit comme nouvelle version par `apresModification`.
          ({String corps, String motif})? texteModifie;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cfaLectureSeule(c),
            cfaKpis(cfaKpisTypesPiece(types: rows.length, tarifes: rows.where((r) => cfaVrai(r['tarifCode'])).length, collisions: collisions, delivrees: pieces.actives.length)),
            const SizedBox(height: 16),
            CfaTableau(
              collection: 'typesPiece',
              entite: 'Type de pièce',
              libelleNouveau: 'Nouveau type de pièce',
              titreCreation: 'Type de pièce certifiante',
              prefixeId: 'TPC',
              // Règle « sigle unique » : même sigle + même nom + même sens = doublon refusé ; même sigle, autre pièce = collision signalée, sigle CMA-1, CMA-2…
              sigle: const SigleUnique(champ: 'sigle', champLibelle: 'libelle', champsSens: [_champSens], entite: 'type de pièce'),
              // Catalogue livré VIDE (06/12/2026) : l'écran dit comment le remplir, par l'import en tête d'écran ou à la main.
              messageVide: 'Aucun type de pièce enregistré. Le catalogue est livré vide : importez le classeur par « Importer » (en tête de l’écran), ou créez un type par « Nouveau type de pièce ».',
              nomExport: 'types-piece',
              actions: [
                // Réservé à qui peut écrire sur l'écran ET détient le GESTE réservé `sigles_resoudre_collisions` (Direction, 23/11/2026 : droit distinct, réglé à la fiche de rôle) :
                // ABSENT sinon, jamais grisé ; absent aussi quand il n'y a plus de collision.
                if (c.droit.editer && enCollision.isNotEmpty && _peutResoudre(c))
                  BoutonSigh(
                      key: const Key('cfa:resoudre-collisions'),
                      libelle: 'Résoudre les collisions',
                      icone: LucideIcons.triangleAlert,
                      variante: VarianteBouton.secondaire,
                      taille: TailleBouton.sm,
                      onPressed: () => _resoudreCollisions(ctx, c, col, pieces)),
                // Réservé à qui écrit l'écran ET détient `certificat_modeles_regler` ; ABSENT sinon, et absent quand aucun type sans texte ne correspond à un modèle proposé.
                if (c.droit.editer && aAdopter > 0)
                  BoutonSigh(
                      key: const Key('cfa:adopter-modeles'),
                      libelle: 'Adopter les modèles proposés ($aAdopter, à valider)',
                      icone: LucideIcons.fileCheck,
                      variante: VarianteBouton.secondaire,
                      taille: TailleBouton.sm,
                      onPressed: () => adopterModelesProposes(ctx, c)),
              ],
              lignes: (a) => trierPar(a, (r) => r['libelle']),
              colonnes: [
                ColonneTableau(
                    cle: 'sigle',
                    libelle: 'Sigle',
                    texte: (r) => '${r['sigle'] ?? ''}${enCollision.containsKey(cfaSigle(r['sigle'])) ? ' collision' : ''}',
                    rendu: (_, r) => Row(mainAxisSize: MainAxisSize.min, children: [
                          cfaCode(r['sigle']),
                          if (enCollision.containsKey(cfaSigle(r['sigle']))) ...[const SizedBox(width: 8), const BadgeSigh('collision', ton: TonSigh.attention)],
                        ])),
                const ColonneTableau(cle: 'libelle', libelle: 'Pièce'),
                const ColonneTableau(cle: 'direction', libelle: 'Direction'),
                ColonneTableau(cle: 'moduleCible', libelle: 'Module cible', texte: (r) => cfaOuTiret(r['moduleCible'])),
                ColonneTableau(cle: 'obligatoire', libelle: 'Obligatoire', texte: (r) => r['obligatoire'] == true ? 'Obligatoire' : 'Facultative'),
                ColonneTableau(
                    cle: 'tarifCode',
                    libelle: 'Tarif',
                    droite: true,
                    texte: (r) {
                      final t = cfaVrai(r['tarifCode']) ? _tarif(c.magasin, r['tarifCode'], c.aujourdhui) : null;
                      return t == null ? '—' : (t['prixNonAssure'] == null ? 'à valider' : cfaMoney(t['prixNonAssure'], devise: true));
                    }),
                // Le groupe de taxe DGI de la prestation du type (Configuration v2, 07/12/2026) : vide par défaut, en attente du comptable.
                ColonneTableau(
                    cle: 'groupeTaxe',
                    libelle: 'Groupe de taxe',
                    texte: (r) => cfaVrai(r['tarifCode']) ? texteGroupeTaxe(groupeTaxeDuCode(c.magasin, r['tarifCode'])) : '—',
                    rendu: (_, r) => cfaVrai(r['tarifCode']) ? celluleGroupeTaxe(groupeTaxeDuCode(c.magasin, r['tarifCode'])) : const Text('—')),
              ],
              champs: (e) => [
                const ChampDef(nom: 'sigle', libelle: 'Sigle de référence', requis: true, aide: 'Le nom court de la pièce, repris dans son numéro de référence.'),
                const ChampDef(nom: 'libelle', libelle: 'Intitulé de la pièce', requis: true),
                const ChampDef(nom: 'direction', libelle: 'Direction émettrice', requis: true, aide: 'Le segment technique du numéro de référence (par exemple DG/DE ou CN) ; la Direction émettrice s’affiche en clair.'),
                // Configuration v2 (07/12/2026) : le module cible (où la pièce se délivre) et son caractère obligatoire ou facultatif.
                ChampDef(nom: 'moduleCible', libelle: 'Module cible', type: TypeChamp.select, options: [
                  const OptionChamp('', '—'),
                  for (final m in const [('M1', 'M1 Patients'), ('M2', 'M2 Consultations'), ('M3', 'M3 Hospitalisation et bloc'), ('M4', 'M4 Maternité'), ('M5', 'M5 Laboratoire'), ('M10', 'M10 Ressources humaines')])
                    OptionChamp(m.$1, m.$2),
                ]),
                const ChampDef(nom: 'obligatoire', libelle: 'Pièce obligatoire (sinon facultative)', type: TypeChamp.case_),
                // La ligne de tarification et le prix ne se saisissent PAS ici (décision de la Direction du 21/11/2026) : le bouton « Tarifer » de la ligne ouvre la modale de « Tarifs et prix »,
                // crée la prestation de la famille CERTIFICAT au besoin et y rattache le type.
                const ChampDef(nom: 'exigeSignataire', libelle: 'Exige un médecin signataire', type: TypeChamp.case_, aide: 'Décoché : la pièce se délivre sans signataire et s’imprime sans bloc de signature.'),
                const ChampDef(nom: 'delaiValiditeJours', libelle: 'Délai de validité (jours)', type: TypeChamp.nombre, aide: 'Facultatif : vide, la pièce n’expire pas. Sinon la pièce porte « Valable jusqu’au … ».'),
                // La TRAME (gabarit des mentions saisies au cabinet : durée, terme…) se lit de la fiche, jamais d'une table du code (25/11/2026). Les gabarits sont la configuration du logiciel.
                ChampDef(
                    nom: 'trame',
                    libelle: 'Trame (gabarit de texte)',
                    type: TypeChamp.select,
                    options: [const OptionChamp('', '— Aucune : corps libre —'), for (final t in patTramesProposees()) OptionChamp(t.$1, t.$2)],
                    aide: 'Facultatif : les mentions à saisir à la délivrance (durée du repos, terme de la grossesse…).'),
                // Le texte en vigueur, en ÉDITEUR RICHE, à la création ET à la modification (Direction, 25/11/2026 : il avait disparu de la modale de modification). À la modification, le texte
                // en vigueur est prérempli ; le changer pose une NOUVELLE VERSION datée du jour (motif obligatoire, l'ancienne est conservée) ; sans le geste réservé, il se lit sans se modifier.
                ChampDef(
                    nom: 'texteVigueur',
                    libelle: 'Texte en vigueur',
                    type: TypeChamp.texteRiche,
                    lignes: 8,
                    col: ColChamp.plein,
                    variables: variablesInsertables(),
                    // L'EXPLICATION DES VARIABLES (Direction, 25/11/2026) : sous le champ, « Variables à utiliser », lue du moteur, avec « Insérer » à la position du curseur ; même panneau à l'ajout et à
                    // la modification.
                    panneauVariables: true,
                    lectureSeule: e != null && !peutReglerTexteVigueur(c),
                    aide: e == null
                        ? 'Facultatif. Insérer une variable avec le bouton de la barre d’outils : elle est remplacée par la valeur réelle à la délivrance.'
                        : (peutReglerTexteVigueur(c)
                            ? 'Modifier le texte pose une nouvelle version, en vigueur dès aujourd’hui ; l’ancienne est conservée et aucun certificat délivré ne change.'
                            : 'Lecture seule : régler le texte des certificats est un geste réservé.')),
                if (e != null && peutReglerTexteVigueur(c))
                  ChampDef(
                      nom: 'motifTexte',
                      libelle: 'Motif de la modification du texte',
                      type: TypeChamp.textarea,
                      lignes: 2,
                      col: ColChamp.plein,
                      requisSi: (v) => '${v['texteVigueur'] ?? ''}' != _texteEnVigueur(c, e)),
              ],
              valeursInitiales: () => const {'exigeSignataire': true},
              preparer: (f) => {...f, if (f['exigeSignataire'] == null) 'exigeSignataire': true, 'trame': '${f['trame'] ?? ''}', 'texteVigueur': _texteEnVigueur(c, f)},
              avant: (ctx2, s, e) {
                final refus = patRefusTypePiece(s);
                if (refus != null) {
                  ToastsSigh.afficher(ctx2, 'Type de pièce refusé.', type: TypeToast.erreur, detail: '${refus.code} — ${refus.motif} ${refus.geste}', duree: const Duration(seconds: 10));
                  return false;
                }
                final texte = '${s['texteVigueur'] ?? ''}';
                texteModifie = null;
                if (e != null && s.containsKey('motifTexte') && texte != _texteEnVigueur(c, e)) {
                  // Le texte modifié : une nouvelle version, mêmes refus que « Texte en vigueur » (geste relu, variable inconnue, texte vide ou illisible), AVANT toute écriture.
                  if (!peutReglerTexteVigueur(c)) {
                    ToastsSigh.afficher(ctx2, 'Texte refusé.',
                        type: TypeToast.erreur, detail: 'GESTE_RESERVE — Le droit a été retiré à ce rôle. Demander à la Direction de le rétablir (fiche de droits).', duree: const Duration(seconds: 10));
                    return false;
                  }
                  final r = patRefusModeleRiche(trameId: patTrameDuType('${e['id']}', s), corps: texte, motif: '${s['motifTexte'] ?? ''}', dateEffet: iso(c.aujourdhui), aujourdhui: iso(c.aujourdhui));
                  if (r != null) {
                    ToastsSigh.afficher(ctx2, 'Texte refusé.', type: TypeToast.erreur, detail: '${r.code} — ${r.motif} ${r.geste}', duree: const Duration(seconds: 10));
                    return false;
                  }
                  texteModifie = (corps: texte, motif: '${s['motifTexte']}');
                }
                if (e == null && !texteRicheVide(texte)) {
                  // Le texte posé à la création est une version comme une autre : date d'effet aujourd'hui, mêmes refus (variable inconnue, trame, texte illisible). Le geste réservé s'applique aussi.
                  if (!peutReglerTexteVigueur(c)) {
                    ToastsSigh.afficher(ctx2, 'Texte refusé.',
                        type: TypeToast.erreur,
                        detail: 'GESTE_RESERVE — Poser le texte en vigueur d’un certificat est réservé (« Régler les modèles de texte des certificats »). Créer le type sans texte, ou demander ce droit à la Direction.',
                        duree: const Duration(seconds: 10));
                    return false;
                  }
                  final r = patRefusModeleRiche(trameId: patTrameDuType('', s), corps: texte, motif: 'Texte initial', dateEffet: iso(c.aujourdhui), aujourdhui: iso(c.aujourdhui));
                  if (r != null) {
                    ToastsSigh.afficher(ctx2, 'Texte refusé.', type: TypeToast.erreur, detail: '${r.code} — ${r.motif} ${r.geste}', duree: const Duration(seconds: 10));
                    return false;
                  }
                }
                texteInitial = e == null && !texteRicheVide(texte) ? texte : null;
                return true;
              },
              fiche: (s, e) {
                final delai = int.tryParse('${s['delaiValiditeJours'] ?? ''}'.trim());
                return {
                  for (final k in s.entries)
                    if (k.key != 'texteVigueur' && k.key != 'motifTexte' && k.key != 'trame') k.key: k.value,
                  'exigeSignataire': s['exigeSignataire'] != false,
                  'delaiValiditeJours': delai,
                  // Le champ est porté même vide : « aucune trame » est un CHOIX de la clinique (la reprise des trames d'avant ne le touche pas).
                  'trame': '${s['trame'] ?? ''}'.trim().isEmpty ? '' : '${s['trame']}'.trim(),
                };
              },
              apres: (creee) {
                final t = texteInitial;
                texteInitial = null;
                if (t == null) return;
                poserVersionTexte(c, '${creee['id']}', corps: t, motif: 'Texte initial à la création du type', dateEffet: iso(c.aujourdhui));
              },
              apresModification: (existante, _) {
                final t = texteModifie;
                texteModifie = null;
                if (t == null) return;
                poserVersionTexte(c, '${existante['id']}', corps: t.corps, motif: t.motif, dateEffet: iso(c.aujourdhui));
              },
              // Le PRIX ne se saisit plus dans la modale du type (il bloquait quand l'acte n'existait pas au catalogue) : « Tarifer » / « Modifier le prix » ouvre la modale de prix de « Tarifs et prix »
              // (création de la prestation comprise), et rattache le type à sa prestation.
              // UN TYPE DÉJÀ ATTRIBUÉ NE SE SUPPRIME PLUS (Direction, 01/12/2026) : dès qu'une pièce délivrée (patient interne ou externe) porte ce type, l'archivage est refusé et le message dit pourquoi ;
              // le type reste modifiable (intitulé, sigle, direction, prix), et tout écran qui le lit suit aussitôt.
              refusArchivage: (f) {
                final delivrees = c.magasin.collection('pieces').toutes.where((p) => '${p['typeId']}' == '${f['id']}').length;
                if (delivrees == 0) return null;
                return RefusArchivage(
                    code: 'TYPE_PIECE_ATTRIBUE',
                    motif: 'ce type est déjà attribué.',
                    geste:
                        '« ${f['libelle']} » porte déjà $delivrees pièce${delivrees > 1 ? 's' : ''} délivrée${delivrees > 1 ? 's' : ''} à des patients. Un type attribué ne s’archive pas : le modifier (intitulé, sigle, prix) suffit, et le changement vaut sur tous les écrans.');
              },
              actionsLigneSup: (ctx2, r) => [
                // LE TEXTE EN VIGUEUR (24/11/2026), pour TOUT type : réservé à qui écrit l'écran ET détient le geste `certificat_modeles_regler` ; ABSENT sinon (jamais grisé).
                if (peutReglerTexteVigueur(c))
                  BoutonIcone(key: Key('cfa:modele:${r['id']}'), icone: LucideIcons.fileText, libelle: 'Texte en vigueur', onPressed: () => ouvrirTexteVigueur(ctx2, c, r)),
                if (cfaVrai(r['tarifCode']))
                  BoutonIcone(
                      key: Key('cfa:historique-prix-type:${r['id']}'),
                      icone: LucideIcons.history,
                      libelle: 'Historique des prix',
                      onPressed: () => ouvrirHistoriquePrix(ctx2, c, code: '${r['tarifCode']}', titre: 'Historique du prix : ${r['libelle']}')),
                BoutonIcone(
                    key: Key('cfa:prix-type:${r['id']}'),
                    icone: LucideIcons.tag,
                    libelle: cfaVrai(r['tarifCode']) ? 'Modifier le prix' : 'Tarifer',
                    onPressed: () => _prixDuType(ctx2, c, r)),
                if (cfaVrai(r['tarifCode'])) ...commandeGroupeTaxe(ctx2, c, r['tarifCode'], titre: 'Groupe de taxe — ${r['libelle']}'),
              ],
              detail: (ctx2, r) {
                final t = cfaVrai(r['tarifCode']) ? _tarif(c.magasin, r['tarifCode'], c.aujourdhui) : null;
                final examens = r['examens'] is List ? (r['examens'] as List) : null;
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  DescListeSigh([
                    ('Sigle', '${r['sigle'] ?? ''}'),
                    ('Pièce', '${r['libelle'] ?? ''}'),
                    ('Direction émettrice', CertificatsPoste.libelleDirection(r['direction'])),
                    ('Numérotation', cfaNumerotationPiece(r, c.aujourdhui.year)),
                    ('Tarif', t != null ? (t['prixNonAssure'] == null ? 'à valider' : cfaMoney(t['prixNonAssure'], devise: true)) : 'non tarifé'),
                    ('Couverture', t != null ? (t['assurable'] == 'sos' ? 'SOS seule' : 'aucune') : '—'),
                    ('Signataire', patExigeSignataire(r) ? 'Un médecin signataire est exigé' : 'Aucun signataire exigé'),
                    ('Validité', patDelaiValiditeJours(r) == null ? 'Sans limite' : '${patDelaiValiditeJours(r)} jour(s) à compter de la délivrance'),
                    ('Trame', cfaTypeCertificat(patTrameDuType('${r['id']}', r))?.libelle ?? 'Aucune : corps libre'),
                  ]),
                  if (enCollision.containsKey(cfaSigle(r['sigle']))) ...[
                    const SizedBox(height: 16),
                    NoteSigh(
                        'Le sigle ${r['sigle']} est aussi celui de : ${[for (final x in enCollision[cfaSigle(r['sigle'])]!) if (x['id'] != r['id']) '${x['libelle']}'].join(', ')}. Le sigle libre suivant est ${sigleSuivantLibre('${r['sigle']}'.trim(), col.toutes.map((x) => '${x['sigle'] ?? ''}'))} : modifiez ce type pour le prendre, ou utilisez « Résoudre les collisions » (les types déjà utilisés par des pièces gardent leur sigle).',
                        ton: TonSigh.attention,
                        icone: LucideIcons.triangleAlert),
                  ],
                  ...detailTexteVigueur(c, '${r['id']}'),
                  if (examens != null) ...[
                    const SizedBox(height: 16),
                    NoteSigh(
                        'Cette pièce se remplit depuis les résultats validés biologiquement du patient — ${examens.length} examens : ${examens.map((x) => _tarif(c.magasin, x, c.aujourdhui)?['libelle'] ?? '$x').join(', ')}. Un examen non validé ne peut pas y être coché.',
                        icone: LucideIcons.flaskConical),
                  ],
                ]);
              },
              titreDetail: (r) => '${r['libelle']}',
            ),
          ]);
        });
  }
}

/// Le texte en vigueur AUJOURD'HUI du type [type], tel que l'éditeur riche l'ouvre (une ancienne version en texte simple est convertie sans perte) ; vide sans texte.
String _texteEnVigueur(ContexteEcran c, Fiche type) =>
    patCorpsPourEditeur(cleTexteType(c.magasin, '${type['id']}'), c.magasin.collection(colModelesCertificat).actives, iso(c.aujourdhui));

/// Le champ qui fait qu'un même intitulé n'est pas la même pièce : l'émetteur du numéro de référence.
const _champSens = 'direction';

/// Un type de pièce est UTILISÉ quand une pièce délivrée (archivée comprise) porte son sigle et son intitulé, ou le désigne par son identifiant : son sigle ne se touche plus jamais.
bool _typeUtilise(Iterable<Fiche> pieces, Fiche t) =>
    pieces.any((p) => (p['typeId'] != null && p['typeId'] == t['id']) || (cfaSigle(p['sigle']) == cfaSigle(t['sigle']) && '${p['libelle']}' == '${t['libelle']}'));

/// Le geste réservé [geste] dans la matrice en force du poste (fiches de droits, rôle archivé, activité fermée).
bool _peutRegler(ContexteEcran c, String geste) {
  final mat = c.donnees?.matrice;
  return DroitsGestes(fiches: c.magasin.collection('rbac').actives, estArchive: mat?.estArchive, ecranActif: mat?.ecranActif).peut(c.role, geste);
}

/// Le geste réservé `sigles_resoudre_collisions`.
bool _peutResoudre(ContexteEcran c) => _peutRegler(c, gesteSiglesResoudreCollisions);

/// « Résoudre les collisions » : le plan vient de la règle du domaine ([sigleResoudre]) ; les types NON utilisés reçoivent le sigle suivant libre (CMA-1…), les types
/// déjà utilisés par des pièces délivrées gardent le leur et l'utilisateur en est informé. Une confirmation d'abord, un journal par sigle, annulable ; jamais de renumérotation d'une pièce.
Future<void> _resoudreCollisions(BuildContext ctx, ContexteEcran c, CollectionMagasin col, CollectionMagasin pieces) async {
  // Seconde porte : le geste est relu au moment d'agir (la fiche de droits a pu changer pendant que l'écran était ouvert) ; refus nommé, rien n'est écrit.
  if (!_peutResoudre(c)) {
    ToastsSigh.afficher(ctx, 'Résoudre les collisions de sigles est réservé.',
        type: TypeToast.erreur, detail: 'GESTE_RESERVE : ce droit s’attribue au rôle à la fiche de droits (« Résoudre les collisions de sigles »).');
    return;
  }
  final plan = sigleResoudre(actifs: col.actives, tous: col.toutes, estUtilise: (t) => _typeUtilise(pieces.toutes, t));
  final gardes = plan.conserves.isEmpty ? '' : ' Déjà utilisés par des pièces délivrées, ces types gardent leur sigle partagé : ${plan.conserves.map((x) => '« ${x.libelle} » (${x.sigle})').join(', ')}.';
  if (plan.changements.isEmpty) {
    ToastsSigh.afficher(ctx, 'Aucun sigle à ré-attribuer.',
        type: TypeToast.attention,
        detail: 'Les types en collision sont tous déjà utilisés par des pièces délivrées : leur sigle ne se renumérote jamais.$gardes',
        duree: const Duration(seconds: 10));
    return;
  }
  final ok = await confirmerSigh(ctx,
      titre: 'Résoudre les collisions de sigles ?',
      message: '${plan.changements.map((x) => '« ${x.libelle} » : ${x.ancien} devient ${x.nouveau}').join(' ; ')}.$gardes Aucune pièce déjà délivrée n’est renumérotée ; l’opération est journalisée et annulable.',
      libelleOk: 'Ré-attribuer les sigles');
  if (!ok || !ctx.mounted) return;
  final annulations = [for (final x in plan.changements) col.mettreAJour(x.id, {'sigle': x.nouveau, 'ancienSigle': x.ancien})];
  c.magasin.journaliser('Résolution des collisions de sigles', 'CFG', col.entite ?? col.nom, '${plan.changements.length} sigle(s)', null,
      {for (final x in plan.changements) '${x.id}': '${x.ancien} -> ${x.nouveau}'});
  ToastsSigh.afficher(ctx, '${plan.changements.length} sigle(s) ré-attribué(s).',
      type: TypeToast.succes,
      detail: '${plan.changements.map((x) => '${x.ancien} devient ${x.nouveau}').join(' ; ')}.$gardes',
      annuler: () {
        for (final u in annulations) {
          u();
        }
      },
      messageAnnulation: 'Sigles restitués.',
      duree: const Duration(seconds: 12));
}

/// Le sigle comparé : sans espaces ni casse (« cma » et « CMA » sont le même sigle).
String cfaSigle(Object? s) => '${s ?? ''}'.trim().toUpperCase();

/// Les sigles portés par plusieurs pièces actives : sigle normalisé vers ses pièces. Vide quand aucun sigle n'est partagé.
Map<String, List<Fiche>> cfaSiglesEnCollision(Iterable<Fiche> actives) {
  final par = <String, List<Fiche>>{};
  for (final r in actives) {
    final s = cfaSigle(r['sigle']);
    if (s.isNotEmpty) par.putIfAbsent(s, () => []).add(r);
  }
  par.removeWhere((_, v) => v.length < 2);
  return par;
}

/// « Tarifer » / « Modifier le prix » d'un type de pièce : la modale de prix de « Tarifs et prix » (famille CERTIFICAT). Un type sans prestation en reçoit une, créée avec son intitulé, et s'y rattache.
void _prixDuType(BuildContext ctx, ContexteEcran c, Fiche type) {
  void rattacher(String code) => c.magasin.collection('typesPiece').mettreAJour(type['id'], {'tarifCode': code});
  if (cfaVrai(type['tarifCode'])) {
    ouvrirPrixPrestation(ctx, c, code: '${type['tarifCode']}', apres: rattacher);
    return;
  }
  final codes = {for (final p in TarifsPoste.lire(c.magasin).tarifs) '${p['code']}'};
  final base = 'CERT-${cfaSigle(type['sigle']).replaceAll(RegExp(r'[^A-Z0-9]'), '')}';
  final code = codes.contains(base) ? '$base-${type['id']}' : base;
  ouvrirPrixPrestation(ctx, c, creation: {'code': code, 'libelle': type['libelle'], 'famille': 'CERTIFICAT', 'etatAssure': 'unique'}, apres: rattacher);
}

// =============================================================================================================================================
// cfg-certificats
// =============================================================================================================================================

/// `cfg-certificats` — « Tarifs des certificats & attestations » (ex « Certificats médicaux », Direction 24/11/2026) : UNE SEULE SOURCE (Direction, 23/11/2026). L'écran montre les certificats et attestations de la clinique tels que le registre unique de
/// « Certificats & attestations » (M1) les porte : les TYPES sont ceux de « Types de pièces certifiantes » (collection `typesPiece`), les pièces DÉLIVRÉES celles du registre `pieces`, numérotées
/// par la série annuelle de leur sigle, tarifées par la grille et passées par la caisse. Il les LIT : la délivrance, la réédition et l'annulation motivée se font au registre.
///
/// L'ancien registre à huit modèles de cet écran (`certificats`, numérotation « CERT-AAAA-NNNN », sans tarif ni caisse) était une SECONDE source : ses deux listes de types, ses deux numérotations
/// et ses deux compteurs divergeaient (voir `docs/modifications/formulaires-patient-ged-visites-23-11.md`). Il ne délivre plus rien ; ses fiches éventuelles restent lisibles et rééditables
/// (« Ancien registre ») : on ne détruit rien.
class EcranCertificats extends StatelessWidget with EcranMaquette {
  const EcranCertificats({super.key});
  @override
  String get titre => DonneesNavigation.libelleEcranTarifsCertificats;
  @override
  String get description => 'Génération, numérotation et archivage des certificats délivrés par la clinique.';
  @override
  String get regle =>
      'Un seul registre : les types sont ceux de « Types de pièces certifiantes », les pièces délivrées celles de « Certificats & attestations » (Soins › Patients & Dossier médical), numérotées par leur sigle, tarifées par la grille et passées par la caisse. Cet écran les lit ; la délivrance, la réédition et l’annulation motivée (une pièce délivrée s’annule par archivage, elle ne s’efface pas) se font au registre.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer)
        BoutonSigh(libelle: 'Délivrer une pièce', icone: LucideIcons.fileBadge, variante: VarianteBouton.secondaire, onPressed: () => c.aller('m1-pieces')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final pieces = m.collection('pieces');
    final ancien = m.collection('certificats');
    return ListenableBuilder(
        listenable: Listenable.merge([pieces, ancien, m.collection('typesPiece'), m.collection('versionsTarif'), m.collection('patients')]),
        builder: (ctx, _) {
          final rows = pieces.actives;
          final types = typesPiece(m);
          // « Délivrées ce mois » compare l'ANNÉE ET le mois (la maquette ne comparait que le numéro du mois : écart E843, corrigé).
          final mois = '${c.aujourdhui.year}-${c.aujourdhui.month.toString().padLeft(2, '0')}';
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cfaLectureSeule(c),
            cfaKpis(cfaKpisCertificats(
                delivres: rows.length,
                types: types.length,
                ceMois: rows.where((r) => '${r['dateDelivrance']}'.startsWith(mois)).length,
                praticiens: cfaDistincts(rows, 'medecin').length)),
            const SizedBox(height: 16),
            // LES TYPES COURANTS (Direction, 25/11/2026) : la collection `typesPiece` (types actifs), écoutée ; aucune liste en dur. Jeu vidé : l'état vide, dans sa carte.
            CarteSigh(
                key: const Key('cfa:types-courants'),
                titre: 'Types de certificats — cliquer pour rédiger',
                child: types.isEmpty
                    ? const VideSigh('Aucun type de pièce certifiante.',
                        indice: 'Les types se créent ou s’importent à « Types de pièces certifiantes » (Configuration) ; ils apparaissent ici aussitôt.', icone: LucideIcons.fileBadge)
                    : _grille(ctx, c, types, rows)),
            const SizedBox(height: 16),
            _registre(ctx, c, types, rows),
            if (ancien.actives.isNotEmpty) ...[
              const SizedBox(height: 16),
              NoteSigh(
                  'Ancien registre : ${nombre(ancien.actives.length)} certificat(s) délivré(s) avant l’unification des deux registres. Ils restent lisibles et rééditables ; toute nouvelle pièce se délivre au registre unique de « Certificats & attestations ».',
                  key: const Key('cfa:ancien-registre'),
                  ton: TonSigh.attention,
                  icone: LucideIcons.history),
              const SizedBox(height: 12),
              _ancienRegistre(ctx, c, ancien.actives),
            ],
          ]);
        });
  }

  Widget _grille(BuildContext ctx, ContexteEcran c, List<PatTypePiece> types, List<Fiche> rows) => LayoutBuilder(builder: (_, k) {
        final colonnes = k.maxWidth >= 1024 ? 4 : (k.maxWidth >= 640 ? 2 : 1);
        final l = (k.maxWidth - 12 * (colonnes - 1)) / colonnes - 0.001;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (final t in types) SizedBox(width: l, child: _carte(ctx, c, t, rows.where((r) => r['typeId'] == t.id).length)),
        ]);
      });

  /// La carte d'un type : libellé, nombre de pièces délivrées et prix de la grille (« à valider » tant qu'aucun prix n'est décidé, « non tarifé » sans acte). Le texte lu par l'infobulle est
  /// celui du bouton (libellé suivi du compte). La carte ouvre le registre unique, où la pièce se délivre : l'écriture est ABSENTE sans le droit.
  Widget _carte(BuildContext ctx, ContexteEcran c, PatTypePiece t, int n) {
    final sous = n > 0 ? '${nombre(n)} délivré(s)' : 'Aucun délivré';
    final tarif = cfaVrai(t.tarifCode) ? _tarif(c.magasin, t.tarifCode, c.aujourdhui) : null;
    final prix = tarif == null ? 'non tarifé' : (tarif['prixNonAssure'] == null ? 'prix à valider' : cfaMoney(tarif['prixNonAssure'], devise: true));
    return Tooltip(
      message: '${t.libelle}$sous',
      child: InkWell(
        key: Key('cfa:type:${t.id}'),
        borderRadius: BorderRadius.circular(12),
        // La délivrance part du type CHOISI : le registre unique s'ouvre, son formulaire avec ce type. Absente sans le droit d'écrire.
        onTap: c.droit.editer ? () => EcranPieces.delivrerDepuisType(c, t.id) : null,
        child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: JetonsShell.slate200)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: JetonsShell.navy50, borderRadius: BorderRadius.circular(8)),
                  child: const Icon(LucideIcons.fileBadge, size: 16, color: JetonsShell.navy700)),
              const SizedBox(height: 8),
              Text(t.libelle, style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: JetonsShell.slate800)),
              const SizedBox(height: 4),
              Text(sous, style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate400)),
              Text(prix, key: Key('cfa:prix-type:${t.id}'), style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
              // Le texte en vigueur du type (éditeur riche, version datée) : ABSENT sans le droit d'écrire l'écran et le geste réservé `certificat_modeles_regler`.
              if (peutReglerTexteVigueur(c)) ...[
                const SizedBox(height: 8),
                BoutonSigh(
                    key: Key('cfa:texte:${t.id}'),
                    libelle: 'Texte en vigueur',
                    icone: LucideIcons.fileText,
                    variante: VarianteBouton.secondaire,
                    taille: TailleBouton.sm,
                    onPressed: () => ouvrirTexteVigueur(ctx, c, c.magasin.collection('typesPiece').parId(t.id) ?? {'id': t.id, 'libelle': t.libelle})),
              ],
            ])),
      ),
    );
  }

  Widget _registre(BuildContext ctx, ContexteEcran c, List<PatTypePiece> types, List<Fiche> rows) {
    String libelleType(Fiche r) => '${r['libelle'] ?? types.where((t) => t.id == r['typeId']).map((t) => t.libelle).firstOrNull ?? r['typeId']}';
    return TableauSigh(
      titre: 'Registre des certificats délivrés',
      lignes: rows,
      triInitial: 'dateDelivrance',
      sensInitial: 'desc',
      taillePage: 15,
      nomExport: 'certificats',
      messageVide: 'Aucun certificat délivré.',
      filtres: [FiltreTableau(nom: 'typeId', libelle: 'Type', options: [for (final t in types) OptionChamp(t.id, t.libelle)])],
      colonnes: [
        ColonneTableau(cle: 'reference', libelle: 'N°', sansCoupure: true, texte: (r) => '${r['reference'] ?? ''}', rendu: (_, r) => cfaCode(r['reference'])),
        ColonneTableau(cle: 'dateDelivrance', libelle: 'Date', sansCoupure: true, texte: (r) => dateFrM1(r['dateDelivrance']), valeur: (r) => r['dateDelivrance']),
        ColonneTableau(
            cle: 'patient',
            libelle: 'Patient',
            texte: (r) => '${r['patient'] ?? ''} ${r['patientCode'] ?? ''}',
            rendu: (_, r) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('${r['patient'] ?? ''}', style: const TextStyle(fontSize: 14, height: 20 / 14, color: JetonsShell.slate800)),
                  cfaCode(r['patientCode']),
                ])),
        ColonneTableau(cle: 'libelle', libelle: 'Type', texte: libelleType, rendu: (_, r) => BadgeSigh(libelleType(r), ton: TonSigh.navy)),
        const ColonneTableau(cle: 'medecin', libelle: 'Praticien signataire'),
        ColonneTableau(cle: 'montant', libelle: 'Montant', droite: true, texte: (r) => r['montant'] == null ? '' : '${r['montant']}', rendu: (_, r) => Text(r['montant'] == null ? (r['prixAValider'] == true ? 'prix à valider' : 'non tarifé') : cfaMoney(r['montant'], devise: true))),
      ],
      actionsLigne: (ctx2, r) => [
        BoutonIcone(icone: LucideIcons.printer, libelle: 'Rééditer', onPressed: () => afficherApercu(ctx2, EcranPieces.piece(ctx2, r))),
        BoutonIcone(icone: LucideIcons.externalLink, libelle: 'Ouvrir au registre unique', onPressed: () => c.aller('m1-pieces')),
      ],
    );
  }

  Widget _ancienRegistre(BuildContext ctx, ContexteEcran c, List<Fiche> rows) {
    String libelleType(Object? id) => cfaTypeCertificat(id)?.libelle ?? '$id';
    return TableauSigh(
      titre: 'Ancien registre des certificats (lecture seule)',
      lignes: rows,
      triInitial: 'date',
      sensInitial: 'desc',
      taillePage: 15,
      nomExport: 'certificats-ancien-registre',
      messageVide: 'Aucun certificat.',
      colonnes: [
        ColonneTableau(cle: 'numero', libelle: 'N°', sansCoupure: true, texte: (r) => '${r['numero'] ?? ''}', rendu: (_, r) => cfaCode(r['numero'])),
        ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (r) => dateFrM1(r['date']), valeur: (r) => r['date']),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''} ${r['patientCode'] ?? ''}'),
        ColonneTableau(cle: 'type', libelle: 'Type', texte: (r) => libelleType(r['type'])),
        const ColonneTableau(cle: 'praticien', libelle: 'Praticien signataire'),
      ],
      actionsLigne: (ctx2, r) => [BoutonIcone(icone: LucideIcons.printer, libelle: 'Rééditer', onPressed: () => _imprimerAncien(ctx2, c, r))],
    );
  }

  void _imprimerAncien(BuildContext ctx, ContexteEcran c, Fiche r) {
    final t = cfaTypeCertificat(r['type']);
    final p = c.magasin.collection('patients').parId(r['patientId']);
    cfaImprimer(ctx,
        titre: (t?.libelle ?? 'CERTIFICAT MÉDICAL').toUpperCase(),
        sousTitre: '${r['numero']}',
        cartouche: [
          ('Patient', '${r['patient']}'),
          ('Dossier', '${r['patientCode']}'),
          ('Âge', ageTexte(p, c.aujourdhui)),
          ('Date de délivrance', dateFrM1(r['date'])),
          ('Praticien', '${r['praticien']}'),
          ('N° du certificat', '${r['numero']}'),
        ],
        blocs: [
          BlocTexte('${r['texte'] ?? cfaComposerCertificat(t?.trame ?? '', r)}'),
          const BlocTexte('Certificat établi à la demande de l’intéressé(e) et remis en main propre pour servir et valoir ce que de droit.', italique: true),
        ],
        signatures: [Signature('Le praticien', nom: '${r['praticien']}', mention: 'Signature et cachet')]);
  }
}
