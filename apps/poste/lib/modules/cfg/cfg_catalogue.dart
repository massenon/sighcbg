import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'cfa_commun.dart';
import 'cft_tarifs.dart';
import 'tarifs_ecran.dart';

/// `cfg-catalogue` : « Catalogue tarifaire », le référentiel central qui associe chaque prestation, acte ou produit de santé à un tarif, à des règles de facturation et à des
/// modalités de prise en charge. Il relie l'activité médicale (consultations, actes techniques, séjours, examens, pharmacie) à la facturation du patient et au financement
/// de l'établissement.
///
/// C'est la VUE DE RÉFÉRENCE de « Tarifs et prix » : il LIT le moteur des prix (la même ligne, le même prix en vigueur, la même version) et ne saisit rien. Le tarif ne se
/// modifie pas ici : le lien « Modifier le prix » ouvre la proposition de « Tarifs et prix », et n'existe que pour le profil qui détient le geste de décider un prix.
/// Une composante sans donnée le dit (état vide explicite), jamais une valeur inventée ; un prix absent se dit « à valider », jamais zéro.
class EcranCatalogueTarifaire extends StatelessWidget with EcranMaquette {
  const EcranCatalogueTarifaire({super.key});

  @override
  String get titre => 'Catalogue tarifaire';
  @override
  String get description =>
      'Le référentiel central des prestations, actes et produits de santé : le tarif en vigueur, les règles de facturation et les modalités de prise en charge, en quatre composantes.';
  @override
  String get regle =>
      'Le catalogue tarifaire associe chaque prestation, acte ou produit de santé à un tarif, à des règles de facturation et à des modalités de prise en charge. Il relie l’activité médicale à la facturation du patient et au financement de l’établissement. '
      'Il se lit ici ; le tarif se décide à « Tarifs et prix » (le lien « Modifier le prix » y mène). Un prix absent se dit « à valider », jamais zéro.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      // Le catalogue se lit des prix : son import est celui des tarifs (commande absente sans le droit).
      ...actionsImporter(context, 'tarifs'),
      BoutonSigh(
          libelle: 'Imprimer le catalogue',
          icone: LucideIcons.printer,
          variante: VarianteBouton.secondaire,
          onPressed: () => _imprimer(context, c, _toutesLesLignes(c))),
      if (_peutVoirTarifs(c))
        BoutonSigh(libelle: 'Ouvrir « Tarifs et prix »', icone: LucideIcons.tag, variante: VarianteBouton.secondaire, onPressed: () => c.aller('cfg-tarifs')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([
          m.collection('tarifs'),
          m.collection('versionsTarif'),
          m.collection('produits'),
          m.collection('actes'),
          m.collection('analyses'),
          m.collection('garanties'),
        ]),
        builder: (ctx, _) {
          final parComposante = {for (final k in _composantes) k.id: _lignesDe(c, k)};
          final toutes = [for (final l in parComposante.values) ...l];
          final sansPrix = toutes.where((r) => r['etat'] == 'Sans prix en vigueur').length;
          final provisoires = toutes.where((r) => r['etat'] == 'Provisoire').length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cfaLectureSeule(c),
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Lignes du catalogue', valeur: nombre(toutes.length), icone: LucideIcons.bookMarked, indice: 'au jour du ${dateFR(c.aujourdhui)}'),
              KpiSigh(libelle: 'Prix en vigueur', valeur: nombre(toutes.length - sansPrix), icone: LucideIcons.badgeCheck, ton: TonSigh.succes),
              KpiSigh(
                  libelle: 'Prix provisoires', valeur: nombre(provisoires), icone: LucideIcons.hourglass, ton: provisoires > 0 ? TonSigh.attention : TonSigh.succes, indice: 'à valider par la Direction'),
              KpiSigh(
                  libelle: 'Sans prix en vigueur',
                  valeur: nombre(sansPrix),
                  icone: LucideIcons.triangleAlert,
                  ton: sansPrix > 0 ? TonSigh.danger : TonSigh.succes,
                  indice: 'ligne non facturable'),
            ]),
            // ÉTAT VIDE (Direction, 24/11/2026) : la livraison sans jeu ne porte ni tarif, ni produit, ni analyse.
            if (toutes.isEmpty) ...[
              const SizedBox(height: 12),
              CarteSigh(
                  titre: 'Catalogue vide',
                  child: VideSigh('Le catalogue tarifaire est vide : aucune prestation n’est tarifée sur ce poste.',
                      key: const Key('cfg-catalogue:vide'),
                      indice: 'Cette installation est livrée sans grille de prix. Chargez les tarifs par « Importer » (ou à « Tarifs et prix »), puis les produits à « Référentiel produits » : le catalogue se remplit de lui-même. Un prix absent se dit « à valider », jamais zéro.',
                      icone: LucideIcons.bookMarked,
                      action: Wrap(spacing: 8, children: [
                        ...actionsImporter(ctx, 'tarifs'),
                        if (_peutVoirTarifs(c)) BoutonSigh(libelle: 'Ouvrir « Tarifs et prix »', icone: LucideIcons.tag, variante: VarianteBouton.secondaire, onPressed: () => c.aller('cfg-tarifs')),
                      ]))),
            ],
            const SizedBox(height: 16),
            OngletsSigh(onglets: [
              for (final k in _composantes)
                OngletDef(
                    id: k.id,
                    libelle: k.libelle,
                    compte: parComposante[k.id]!.length,
                    construire: (_) => _OngletComposante(c: c, composante: k, lignes: parComposante[k.id]!)),
            ]),
          ]);
        });
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Les quatre composantes
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une composante du catalogue : les codes de famille de tarif qu'elle regroupe (les codes sont ceux de l'énumération structurelle, jamais un réglage) et la phrase qui la décrit.
class _Composante {
  const _Composante(this.id, this.libelle, this.note, this.familles, this.vide, {this.produits = false});
  final String id;
  final String libelle;
  final String note;
  final List<String> familles;
  final String vide;

  /// La pharmacie se lit du référentiel des produits (et du moteur des prix pour la couverture), pas d'une famille de prestations.
  final bool produits;
}

const _composantes = [
  _Composante(
      'actes',
      'Actes médicaux et techniques',
      'Consultations, actes opératoires et techniques, soins infirmiers, gynéco-obstétrique et certificats, codifiés selon les nomenclatures internes de la clinique.',
      ['CONSULTATION', 'ACTE', 'AMI', 'GYNECO', 'CERTIFICAT'],
      'Aucun acte médical ou technique n’est tarifé à ce jour. Un acte se tarife à « Tarifs et prix » (« Nouvelle prestation »).'),
  _Composante(
      'sejours',
      'Séjours et forfaits',
      'Forfaits d’hospitalisation et journées d’hébergement (la journée par type de chambre). Aucun groupe de séjours n’est tenu par le logiciel.',
      ['HOSPITALISATION'],
      'Aucun séjour, aucune journée d’hébergement et aucun forfait n’est tarifé à ce jour : rien n’est affiché plutôt que de supposer un tarif. Le prix de la journée se fixe à « Chambres & lits » (par catégorie de chambre) ou à « Tarifs et prix » (famille Hospitalisation).'),
  _Composante(
      'examens',
      'Examens médico-techniques',
      'Analyses de laboratoire et imagerie médicale. Les explorations fonctionnelles n’ont pas de famille propre dans le référentiel des prix : elles apparaissent ici dès qu’elles y sont tarifées.',
      ['LABO', 'IMAGERIE'],
      'Aucune analyse, aucun examen d’imagerie ni aucune exploration n’est tarifé à ce jour.'),
  _Composante(
      'pharmacie',
      'Pharmacie et consommables',
      'Médicaments, dispositifs médicaux et fournitures facturables. Un médicament se facture au prix d’achat, sans marge ; son prix se décide avec le prix d’achat qui le fonde.',
      ['PRODUIT'],
      'Aucun produit de santé n’est référencé à ce jour.',
      produits: true),
];

/// Les modes de facturation : lus de la ligne quand elle le dit (`modeFacturation`, `inclusDans`) ; sinon déduits de la famille (la journée d'hospitalisation se facture à la journée,
/// tout le reste à l'acte, c'est-à-dire une ligne de facture par prestation délivrée).
String _modeFacturation(Map<String, Object?> r) {
  if ('${r['inclusDans'] ?? ''}'.isNotEmpty) return 'Inclus dans le forfait ${r['inclusDans']}';
  if ('${r['modeFacturation'] ?? ''}'.isNotEmpty) return '${r['modeFacturation']}';
  if (r['famille'] == 'HOSPITALISATION') return 'À la journée';
  return 'À l’acte';
}

/// Les lignes d'une composante, lues du moteur des prix (jamais recalculées ici).
List<Map<String, Object?>> _lignesDe(ContexteEcran c, _Composante k) {
  final prix = lignesPrixDuJour(c, (p) => k.familles.contains(p['famille']));
  final res = <Map<String, Object?>>[];
  if (!k.produits) {
    for (final p in prix) {
      res.add({...p, 'composante': k.libelle, 'mode': _modeFacturation(p), 'sousFamille': libellePrixFamille(p['famille']), 'nature': 'prestation'});
    }
    return res;
  }
  // Pharmacie : une ligne par produit actif. Le tarif est le PRIX DE VENTE EN VIGUEUR (dérivé du prix d'achat, RG-02) ; la couverture et l'état viennent de la ligne du moteur des prix.
  final parCode = {for (final p in prix) '${p['code']}': p};
  for (final pr in c.magasin.collection('produits').actives) {
    final code = '${pr['code'] ?? pr['id']}';
    final l = parCode[code];
    final vente = venteDuJour(c, pr);
    final achat = achatDuJour(c, pr);
    final sans = vente == null;
    res.add({
      'id': pr['id'],
      'code': code,
      'libelle': pr['designation'],
      'famille': 'PRODUIT',
      'secteur': null,
      'na': vente,
      'pa': vente,
      'etatAssure': sans ? 'manquant' : 'unique',
      'nc': l?['nc'] ?? false,
      'achat': achat,
      'depuis': l?['depuis'],
      'version': l?['version'],
      'attente': l?['attente'] ?? 0,
      'avenir': l?['avenir'] ?? 0,
      'etat': l != null ? (sans ? 'Sans prix en vigueur' : l['etat']) : (sans ? 'Sans prix en vigueur' : 'En vigueur'),
      'couverture': l?['couverture'] ?? 'Toutes compagnies',
      'source': l?['source'] ?? pr['source'],
      'alias': l?['alias'] ?? '',
      'composante': k.libelle,
      'mode': _modeFacturation({'famille': 'PRODUIT', ...?l}),
      'sousFamille': '${pr['categorie'] ?? 'Produit'}',
      'nature': 'produit',
    });
  }
  return res;
}

List<Map<String, Object?>> _toutesLesLignes(ContexteEcran c) => [for (final k in _composantes) ..._lignesDe(c, k)];

bool _peutVoirTarifs(ContexteEcran c) => c.donnees?.matrice.peutVoir(c.role, 'cfg-tarifs') ?? true;

String _argent(Object? x) => x == null ? 'à valider' : money(x, avecDevise: false);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'onglet d'une composante
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _OngletComposante extends StatelessWidget {
  const _OngletComposante({required this.c, required this.composante, required this.lignes});
  final ContexteEcran c;
  final _Composante composante;
  final List<Map<String, Object?>> lignes;

  @override
  Widget build(BuildContext context) {
    final peutDecider = peutDeciderUnPrix(c);
    final sousFamilles = {for (final l in lignes) '${l['sousFamille']}'}.toList()..sort();
    return cfaPile([
      NoteSigh(composante.note, icone: LucideIcons.info),
      if (lignes.isEmpty)
        // L'état vide est dit, en toutes lettres : aucune valeur inventée pour une composante que la clinique n'a pas tarifée. Il REMPLIT le corps de l'onglet (carte blanche, icône bleue,
        // phrase, geste « Ajouter ») au lieu d'un petit bandeau au-dessus d'un grand vide (Direction, 02/12/2026).
        _EtatVideComposante(c: c, composante: composante)
      else
        TableauSigh(
          lignes: trierPar(lignes, (r) => r['code']),
          taillePage: 15,
          nomExport: 'catalogue-tarifaire-${composante.id}',
          messageVide: 'Aucune ligne ne correspond à la recherche ou aux filtres.',
          filtres: [
            if (sousFamilles.length > 1) FiltreTableau(nom: 'sousFamille', libelle: composante.produits ? 'Catégorie' : 'Famille', options: [for (final f in sousFamilles) OptionChamp(f)]),
            FiltreTableau(nom: 'etat', libelle: 'État du prix', options: [for (final e in etatsPrixPossibles) OptionChamp(e)]),
            const FiltreTableau(nom: 'couverture', libelle: 'Prise en charge', options: [OptionChamp('Toutes compagnies'), OptionChamp('SOS seule'), OptionChamp('Non couvert')]),
            FiltreTableau(nom: 'mode', libelle: 'Facturation', options: [for (final f in ({for (final l in lignes) '${l['mode']}'}.toList()..sort())) OptionChamp(f)]),
          ],
          colonnes: [
            ColonneTableau(cle: 'code', libelle: 'Code', sansCoupure: true, texte: (r) => '${r['code']}', rendu: (_, r) => cfaCode(r['code'])),
            const ColonneTableau(cle: 'libelle', libelle: 'Désignation'),
            ColonneTableau(cle: 'sousFamille', libelle: composante.produits ? 'Catégorie' : 'Famille', texte: (r) => '${r['sousFamille']}'),
            ColonneTableau(
                cle: 'na',
                libelle: 'Tarif non assuré',
                droite: true,
                valeur: (r) => r['na'] ?? -1,
                texte: (r) => _argent(r['na']),
                rendu: (_, r) => r['na'] == null
                    ? const Text('à valider', style: TextStyle(fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic, color: JetonsShell.danger600))
                    : Text(money(r['na'], avecDevise: false), style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: JetonsShell.slate700))),
            ColonneTableau(cle: 'pa', libelle: 'Tarif assuré', droite: true, texte: texteAssurePrix, rendu: (_, r) => celluleAssurePrix(r)),
            const ColonneTableau(cle: 'mode', libelle: 'Facturation'),
            const ColonneTableau(cle: 'couverture', libelle: 'Prise en charge'),
            // Direction, 06/12/2026 : le service d'imputation (le secteur de la ligne du moteur des prix) et « remboursable assurance », LUS de la ligne, jamais saisis ici.
            ColonneTableau(cle: 'secteur', libelle: 'Service d’imputation', texte: (r) => '${r['secteur'] ?? ''}'.isEmpty ? '—' : '${r['secteur']}'),
            ColonneTableau(
                cle: 'remboursable',
                libelle: 'Remboursable assurance',
                valeur: (r) => r['couverture'] == 'Non couvert' ? 'Non' : 'Oui',
                texte: (r) => r['couverture'] == 'Non couvert' ? 'Non' : (r['couverture'] == 'SOS seule' ? 'Oui (SOS seule)' : 'Oui')),
            ColonneTableau(cle: 'etat', libelle: 'État du prix', texte: (r) => '${r['etat']}', rendu: (_, r) => badgeEtatPrix(r)),
          ],
          actionsLigne: (ctx, r) => [
            BoutonIcone(key: Key('cat:detail:${r['code']}'), icone: LucideIcons.eye, libelle: 'Consulter', onPressed: () => _detail(ctx, c, r, peutDecider)),
            // « Modifier le prix » : un LIEN vers la décision de « Tarifs et prix », jamais un champ de saisie ; absent sans le geste de décider un prix.
            if (peutDecider && r['nature'] == 'prestation')
              BoutonIcone(key: Key('cat:modifier:${r['code']}'), icone: LucideIcons.tag, libelle: 'Modifier le prix', onPressed: () => ouvrirPrixPrestation(ctx, c, code: '${r['code']}')),
            if (peutDecider && r['nature'] == 'produit' && (c.donnees?.matrice.peutVoir(c.role, 'm6-produits') ?? false))
              BoutonIcone(key: Key('cat:modifier:${r['code']}'), icone: LucideIcons.tag, libelle: 'Modifier le prix', onPressed: () => c.aller('m6-produits')),
          ],
        ),
    ], espace: 12);
  }
}

/// L'état vide d'une composante : une carte qui occupe la hauteur de la page, l'icône de la composante en bleu santé, la phrase qui dit pourquoi, et le geste « Ajouter » (absent sans le droit
/// de voir l'écran où l'on ajoute : une commande interdite est absente, pas grisée).
class _EtatVideComposante extends StatelessWidget {
  const _EtatVideComposante({required this.c, required this.composante});
  final ContexteEcran c;
  final _Composante composante;

  /// L'écran où l'on AJOUTE une ligne de cette composante : la chambre et son prix pour les séjours, le référentiel des produits pour la pharmacie, « Tarifs et prix » pour le reste.
  String get _ecranAjout => switch (composante.id) {
        'sejours' => 'm3-chambres',
        'pharmacie' => 'm6-produits',
        _ => 'cfg-tarifs',
      };

  static IconData _icone(String id) => switch (id) {
        'sejours' => LucideIcons.bedDouble,
        'examens' => LucideIcons.flaskConical,
        'pharmacie' => LucideIcons.pill,
        _ => LucideIcons.stethoscope,
      };

  @override
  Widget build(BuildContext context) {
    final haut = MediaQuery.sizeOf(context).height;
    final peut = c.donnees?.matrice.peutVoir(c.role, _ecranAjout) ?? true;
    return Container(
        key: Key('cat:vide:${composante.id}'),
        constraints: BoxConstraints(minHeight: (haut - 430).clamp(280.0, 640.0)),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: JetonsShell.slate200)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: JetonsShell.navy50, shape: BoxShape.circle),
              child: Icon(_icone(composante.id), size: 34, color: JetonsShell.navy700)),
          const SizedBox(height: 16),
          Text('Aucune ligne dans « ${composante.libelle} »',
              textAlign: TextAlign.center, style: const TextStyle(color: JetonsShell.navy900, fontSize: 16, height: 24 / 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Text(composante.vide, textAlign: TextAlign.center, style: const TextStyle(color: JetonsShell.slate600, fontSize: 14, height: 20 / 14))),
          if (peut) ...[
            const SizedBox(height: 20),
            BoutonSigh(key: Key('cat:ajouter:${composante.id}'), libelle: 'Ajouter', icone: LucideIcons.plus, onPressed: () => c.aller(_ecranAjout)),
          ],
        ]));
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le détail d'une ligne
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les garanties des assureurs EN VIGUEUR qui nomment cette prestation par son libellé. Une garantie se pose par catégorie ou par libellé, jamais par code de prestation : sans
/// libellé commun, le catalogue ne présume rien et renvoie à la règle de prise en charge de la caisse (RG-09).
List<Map<String, Object?>> _garantiesDe(ContexteEcran c, Map<String, Object?> r) {
  final libelle = '${r['libelle']}'.trim().toLowerCase();
  if (libelle.isEmpty) return const [];
  final actives = c.magasin.collection('garanties').actives;
  final enVigueur = garantiesEnVigueur(actives, tarIso(c.aujourdhui));
  return [for (final g in enVigueur) if ('${g['libelle']}'.trim().toLowerCase() == libelle) g];
}

void _detail(BuildContext ctx, ContexteEcran c, Map<String, Object?> r, bool peutDecider) {
  final garanties = _garantiesDe(c, r);
  afficherTiroir<void>(ctx,
      titre: '${r['code']} : ${r['libelle']}',
      sousTitre: '${r['composante']}',
      largeurMax: 768,
      corps: cfaPile([
        DescListeSigh([
          ('Code', '${r['code']}'),
          ('Désignation', '${r['libelle']}'),
          ('Composante', '${r['composante']}'),
          (r['nature'] == 'produit' ? 'Catégorie' : 'Famille', '${r['sousFamille']}'),
          ('Tarif non assuré', _argent(r['na'])),
          ('Tarif assuré', texteAssurePrix(r)),
          if (r['nature'] == 'produit') ('Prix d’achat en vigueur', _argent(r['achat'])),
          ('Facturation', '${r['mode']}'),
          ('Prise en charge', '${r['couverture']}'),
          ('État du prix', '${r['etat']}'),
          ('Version en vigueur', r['version'] == null ? 'Aucune' : 'v${r['version']}'),
          ('Origine du prix', '${r['source'] ?? 'Non renseigné'}'),
        ]),
        if ((r['attente'] as num? ?? 0) > 0)
          NoteSigh('${r['attente']} proposition(s) en attente pour cette ligne : le tarif en vigueur ne change pas avant le Oui.', ton: TonSigh.attention, icone: LucideIcons.hourglass),
        if ((r['avenir'] as num? ?? 0) > 0)
          NoteSigh('${r['avenir']} changement(s) de tarif à venir, à leur date d’effet.', ton: TonSigh.info, icone: LucideIcons.calendarClock),
        if (garanties.isEmpty)
          const NoteSigh(
              'Aucune garantie d’assureur ne vise cette prestation par son libellé. La part prise en charge se calcule à la caisse selon la catégorie de garantie du souscripteur, à la date de la pièce.',
              icone: LucideIcons.shieldQuestionMark)
        else
          DescListeSigh([for (final g in garanties) ('${g['assureur'] ?? 'Assureur'}', 'Taux ${g['taux'] ?? 'non renseigné'} %${g['plafond'] != null ? ', plafond ${g['plafond']}' : ''}')]),
        NoteSigh(
            peutDecider
                ? 'Le tarif se modifie à « Tarifs et prix » (commande « Modifier le prix » de la ligne) : une proposition, puis un Oui, à une date d’effet.'
                : 'Le tarif se décide à « Tarifs et prix » ; ce profil ne détient pas le geste de décider un prix.',
            icone: LucideIcons.lock),
      ]));
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'impression
// ---------------------------------------------------------------------------------------------------------------------------------------------

void _imprimer(BuildContext ctx, ContexteEcran c, List<Map<String, Object?>> lignes) {
  final sansPrix = lignes.where((l) => l['etat'] == 'Sans prix en vigueur').length;
  cfaImprimer(ctx,
      titre: 'Catalogue tarifaire',
      sousTitre: 'Tarifs en vigueur au ${dateFR(c.aujourdhui)} : ${lignes.length} lignes',
      cartouche: [
        for (final k in _composantes) (k.libelle, nombre(lignes.where((l) => l['composante'] == k.libelle).length)),
        if (sansPrix > 0) ('Sans prix en vigueur (à valider)', nombre(sansPrix)),
        ('Date d’édition', dateFR(c.aujourdhui)),
      ],
      blocs: [
        BlocTableau(TableauEtat(colonnes: [
          ColonneEtat(libelle: 'Code', valeur: (r) => r['code']),
          ColonneEtat(libelle: 'Désignation', valeur: (r) => r['libelle']),
          ColonneEtat(libelle: 'Composante', valeur: (r) => r['composante']),
          ColonneEtat(libelle: 'Non assuré', droite: true, valeur: (r) => _argent(r['na'])),
          ColonneEtat(libelle: 'Assuré', droite: true, valeur: (r) => texteAssurePrix(r)),
          ColonneEtat(libelle: 'Facturation', valeur: (r) => r['mode']),
          ColonneEtat(libelle: 'Prise en charge', valeur: (r) => r['couverture']),
          ColonneEtat(libelle: 'État', valeur: (r) => r['etat']),
        ], lignes: lignes)),
      ],
      signatures: const [cfaSignDa, Signature('La Direction', qualite: PaiQualite.direction)]);
}
