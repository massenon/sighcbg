import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart' show EcritureRefusee, Magasin;
import '../../donnees/tarifs_poste.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../kit/validation_poste.dart';
import '../../shell/contexte_ecran.dart';
import 'cfa_commun.dart';
import 'cfg_groupe_taxe.dart';
import 'tarifs_ecran.dart';

/// `cfg-tarifs` — « Tarifs et prix » (PRD-TARIFS, lot T6) : l'écran UNIQUE du référentiel de prix. Il remplace `cfa_tarifs.dart` (référentiel tarifaire) et
/// `cfa_catalogue.dart` (catalogue tarifaire) : la caisse, la prescription, les soins, l'imagerie et les certificats lisent UNE liste, au prix EN VIGUEUR à la date de
/// la pièce. Il n'écrit que dans `tarifs` et `versionsTarif` (par `TarifsPoste` : mère) ou dépose une demande que la mère applique (fileul).
///
/// PROPOSER (le droit d'éditer l'écran) et DÉCIDER (Oui ou Non : la liste de rôles de la famille, jamais `editer`) sont deux droits. Une commande d'écriture est ABSENTE sans
/// le droit, jamais grisée. Une proposition ne change rien avant le Oui ; une pièce émise garde son prix.
class EcranTarifsEtPrix extends StatefulWidget with EcranMaquette {
  const EcranTarifsEtPrix({super.key});

  @override
  String get titre => 'Tarifs et prix';
  @override
  String get description => 'Le référentiel de prix unique : prestations, analyses et imagerie, l’historique de chaque prix et les changements en attente de décision.';
  @override
  String get regle =>
      'Une seule liste de prix est lue par la caisse, la prescription, les soins, l’imagerie et les certificats. Le prix d’une pièce est celui qui était en vigueur à la date de la pièce : un changement ne touche jamais une pièce déjà émise, il se versionne par date d’effet. '
      'Proposer un changement et le valider (Oui ou Non) sont deux droits distincts ; une proposition ne change rien avant le Oui. Un prix absent se dit « à valider », jamais zéro.';

  /// L'onglet demandé de l'extérieur (une proposition enregistrée mène aux alertes) : le kit ne porte pas d'ancre globale.
  static final ValueNotifier<String?> versOnglet = ValueNotifier<String?>(null);

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      // « Nouvelle prestation » quitte l'en-tête de page (Direction, 08/12/2026) : elle est dans la barre du TABLEAU de chaque onglet de prestations, adaptée à l'onglet.
      // L'import des tarifs : commande ABSENTE sans le droit d'importer ce jeu (réservé au poste principal).
      ...actionsImporter(context, 'tarifs'),
      BoutonSigh(
          libelle: 'Imprimer la grille',
          icone: LucideIcons.printer,
          variante: VarianteBouton.secondaire,
          onPressed: () => _imprimerGrille(context, c, _lignes(c, (_) => true), 'Grille tarifaire')),
    ];
  }

  @override
  State<EcranTarifsEtPrix> createState() => _EtatTarifs();
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Les données de l'écran
// ---------------------------------------------------------------------------------------------------------------------------------------------

const _codesFamillesPrestations = ['CONSULTATION', 'ACTE', 'HOSPITALISATION', 'AMI', 'GYNECO', 'CERTIFICAT'];

/// Les familles de l'écran des tarifs : les codes sont ceux de l'énumération structurelle (UNE définition), le libellé celui du réglage `libelles.cfg.famillesTarif`.
List<(String, String)> get _famillesPrestations => enumFamillesTarif.paresDe(_codesFamillesPrestations);
const _etatsPrix = ['En vigueur', 'Proposition en attente', 'Changement à venir', 'Provisoire', 'Sans prix en vigueur'];
const _libelleOrigine = {
  'migration': 'Migration des listes d’avant',
  'semence-grille': 'Grille imprimée des analyses',
  'ecran': 'Saisie à l’écran',
  'import': 'Importation',
  'proposition': 'Prix de départ de la Direction',
};

TarifsPoste _tarifs(ContexteEcran c) => tarifsDeLEcran(c);

String _jour(ContexteEcran c) => tarIso(c.aujourdhui);
String _argent(Object? x) => x == null ? 'Non renseigné' : money(x, avecDevise: false);

/// Les lignes du tableau : une par prestation, avec ce qui est en vigueur AUJOURD'HUI et ce qui attend.
List<Map<String, Object?>> _lignes(ContexteEcran c, bool Function(Map<String, Object?>) filtre) {
  final h = TarifsPoste.lire(c.magasin);
  final jour = _jour(c);
  return [
    for (final p in h.tarifs)
      if (p['statut'] != 'archive' && filtre(p))
        () {
          final s = h.instantane(p, jour);
          final vs = h.versionsDe('${p['code']}');
          final attente = vs.where((v) => v['statut'] == 'propose').length;
          final avenir = vs.where((v) => v['statut'] == 'valide' && v['dateEffet'] != null && '${v['dateEffet']}'.compareTo(jour) > 0).length;
          final cause = tarCauseSansPrix(h, p, jour);
          final etat = cause != null
              ? 'Sans prix en vigueur'
              : attente > 0
                  ? 'Proposition en attente'
                  : avenir > 0
                      ? 'Changement à venir'
                      : s!.provisoire
                          ? 'Provisoire'
                          : 'En vigueur';
          final couv = p['assurable'] == 'sos'
              ? 'SOS seule'
              : (p['assurable'] == false || (s != null && s.nc))
                  ? 'Non couvert'
                  : 'Toutes compagnies';
          return <String, Object?>{
            'id': p['id'],
            'code': p['code'],
            'libelle': p['libelle'],
            'famille': p['famille'],
            'secteur': p['secteur'],
            'na': s?.na,
            'pa': s?.pa,
            'etatAssure': s?.etatAssure,
            'nc': s?.nc ?? false,
            'depuis': s?.dateEffet,
            'version': s?.version,
            'attente': attente,
            'avenir': avenir,
            'etat': etat,
            'cause': cause == null ? null : tarCausesSansPrix[cause],
            'causeCle': cause,
            'couverture': couv,
            'libelleGrille': p['libelleGrille'],
            'alias': ((p['codesAlias'] as List?) ?? const []).join(', '),
            'source': p['source'],
            // Le groupe de taxe DGI de la prestation (Configuration v2, 07/12/2026) : vide par défaut, en attente du comptable.
            'groupeTaxe': mecefGroupeTaxeDePrestation(p),
            'groupeTaxeFiltre': texteGroupeTaxe(mecefGroupeTaxeDePrestation(p)),
            // Configuration v2 (07/12/2026) : filtres code / service / catégorie, centre de coût et remboursable (M9).
            'prefixeCode': _prefixeCode(p['code']),
            'secteurFiltre': '${p['secteur'] ?? ''}'.isEmpty ? 'Non renseigné' : '${p['secteur']}',
            'familleFiltre': _libelleFamille(p['famille']),
            'centreCout': p['centreCout'],
            'remboursable': couv == 'Non couvert' ? 'Non' : (couv == 'SOS seule' ? 'Oui (SOS seule)' : 'Oui'),
          };
        }()
  ];
}

/// Le préfixe alphabétique d'un code de prestation (« ECH » de « ECH012 ») : le filtre « Code ».
String _prefixeCode(Object? code) => RegExp(r'^[A-Za-z]+').firstMatch('${code ?? ''}')?.group(0)?.toUpperCase() ?? '—';

/// Le libellé d'un centre de coût (code → « code — libellé »), « Non rattaché » sans lien.
String _libelleCentre(ContexteEcran c, Object? code) {
  if ('${code ?? ''}'.isEmpty) return 'Non rattaché';
  final f = c.magasin.collection('centresCouts').actives.where((x) => x['code'] == code).firstOrNull;
  return f == null ? '$code' : '${f['code']} — ${f['libelle']}';
}

String _libelleFamille(Object? f) {
  for (final x in _famillesPrestations) {
    if (x.$1 == f) return x.$2;
  }
  return f == 'LABO' ? 'Analyses' : (f == 'IMAGERIE' ? 'Imagerie' : '$f');
}

BadgeSigh _badgeEtat(Map<String, Object?> r) => BadgeSigh('${r['etat']}',
    ton: switch (r['etat']) {
      'En vigueur' => TonSigh.succes,
      'Proposition en attente' => TonSigh.attention,
      'Changement à venir' => TonSigh.info,
      'Provisoire' => TonSigh.attention,
      'Sans prix en vigueur' => TonSigh.danger,
      _ => TonSigh.neutre,
    });

String _texteAssure(Map<String, Object?> r) {
  if (r['etat'] == 'Sans prix en vigueur') return 'à valider';
  if (r['etatAssure'] == 'nc') return 'NON COUVERT';
  if (r['etatAssure'] == 'manquant') return 'à valider';
  if (r['etatAssure'] == 'unique') return 'prix unique';
  return money(r['pa'], avecDevise: false);
}

Widget _celluleAssure(Map<String, Object?> r) {
  final t = _texteAssure(r);
  if (t == 'NON COUVERT') return const BadgeSigh('NON COUVERT', ton: TonSigh.attention);
  if (t == 'à valider') return const Text('à valider', style: TextStyle(fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic, color: JetonsShell.danger600));
  if (t == 'prix unique') return const Text('prix unique', style: TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500));
  return Text(t, style: const TextStyle(fontSize: 14, height: 20 / 14, color: JetonsShell.slate700));
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'écran
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _EtatTarifs extends State<EcranTarifsEtPrix> {
  String? _ancre;
  int _cle = 0;

  @override
  void initState() {
    super.initState();
    EcranTarifsEtPrix.versOnglet.addListener(_versOnglet);
    _versOnglet();
  }

  @override
  void dispose() {
    EcranTarifsEtPrix.versOnglet.removeListener(_versOnglet);
    super.dispose();
  }

  void _versOnglet() {
    final o = EcranTarifsEtPrix.versOnglet.value;
    if (o == null) return;
    EcranTarifsEtPrix.versOnglet.value = null;
    setState(() {
      _ancre = o;
      _cle++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        // `actes` et `analyses` : la commande « Valider » et le badge d'attente se lisent sur la fiche de la prestation (un dépôt les signale, `ServiceValidationsDeposees`).
        listenable: Listenable.merge([m.collection('tarifs'), m.collection('versionsTarif'), m.collection('produits'), m.collection('actes'), m.collection('analyses')]),
        builder: (ctx, _) {
          final tous = _lignes(c, (_) => true);
          final h = TarifsPoste.lire(m);
          final peutDecider = _tarifs(c).peutDecider;
          final enAttente = [for (final v in h.versions) if (v['statut'] == 'propose') v];
          final sansPrix = tous.where((r) => r['etat'] == 'Sans prix en vigueur').length;
          int nb(Iterable<String> f) => tous.where((r) => f.contains(r['famille'])).length;
          final produits = m.collection('produits').actives;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cfaLectureSeule(c),
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Prestations tarifées', valeur: nombre(tous.length), icone: LucideIcons.tags, indice: 'au jour du ${dateFR(c.aujourdhui)}'),
              KpiSigh(libelle: 'Prix en vigueur', valeur: nombre(tous.length - sansPrix), icone: LucideIcons.badgeCheck, ton: TonSigh.succes),
              KpiSigh(
                  libelle: 'Propositions en attente',
                  valeur: nombre(enAttente.length),
                  icone: LucideIcons.hourglass,
                  ton: enAttente.isNotEmpty ? TonSigh.attention : TonSigh.succes,
                  indice: 'Oui ou Non à donner'),
              KpiSigh(
                  libelle: 'Sans prix en vigueur',
                  valeur: nombre(sansPrix),
                  icone: LucideIcons.triangleAlert,
                  ton: sansPrix > 0 ? TonSigh.danger : TonSigh.succes,
                  indice: 'ligne non facturable'),
            ]),
            // ÉTAT VIDE (Direction, 24/11/2026) : la livraison sans jeu ne porte aucun tarif. Le dire, et mener à l'import (quand le profil l'a) ou à la saisie.
            if (tous.isEmpty) ...[
              const SizedBox(height: 12),
              CarteSigh(
                  titre: 'Aucune prestation tarifée',
                  child: VideSigh('Aucun tarif n’est chargé sur ce poste.',
                      key: const Key('cft:vide-referentiel'),
                      indice: 'Cette installation est livrée sans grille de prix. Chargez vos classeurs de tarifs par « Importer » (modèle : un classeur par famille, prix non assuré, prix assuré et date d’effet obligatoires), '
                          '${c.droit.editer ? 'ou saisissez la première prestation par « Nouvelle prestation ». ' : ''}Un prix absent se dit « à valider », jamais zéro.',
                      icone: LucideIcons.tags,
                      action: Wrap(spacing: 8, children: actionsImporter(ctx, 'tarifs')))),
            ],
            // VALIDATION EN LOT (Direction, 21/11/2026) : absente sans le geste « décider un prix », absente quand aucun prix n'est provisoire.
            if (peutDecider && tarPrixProvisoires(h, _jour(c)).isNotEmpty) ...[
              const SizedBox(height: 12),
              Align(
                  alignment: Alignment.centerLeft,
                  child: BoutonSigh(
                      key: const Key('cft:valider-lot'),
                      libelle: 'Valider les prix provisoires (${tarPrixProvisoires(h, _jour(c)).length})',
                      icone: LucideIcons.checkCheck,
                      variante: VarianteBouton.secondaire,
                      onPressed: () => _modaleValiderLot(ctx, c))),
            ],
            const SizedBox(height: 16),
            OngletsSigh(
              key: ValueKey('tarifs-$_cle'),
              ancre: _ancre,
              alChangement: (id) => _ancre = id,
              onglets: [
                OngletDef(
                    id: 'prestations',
                    libelle: 'Prestations',
                    compte: nb(_famillesPrestations.map((f) => f.$1)),
                    construire: (_) => _OngletPrestations(c: c, familles: [for (final f in _famillesPrestations) f.$1], note: _notePrestations, vide: 'Aucune prestation dans cette famille.')),
                OngletDef(id: 'analyses', libelle: 'Analyses', compte: nb(const ['LABO']), construire: (_) => _OngletAnalyses(c: c)),
                OngletDef(id: 'imagerie', libelle: 'Imagerie', compte: nb(const ['IMAGERIE']), construire: (_) => _OngletImagerie(c: c)),
                // 16/11/2026 : « prestations sans prix » : toute prestation (acte, analyse créée au catalogue, imagerie, certificat…) sans prix en vigueur, avec son circuit : proposer, puis Oui ou Non.
                OngletDef(id: 'sansprix', libelle: 'Sans prix', compte: sansPrix, construire: (_) => _OngletSansPrix(c: c)),
                // Q19 (16/11/2026) : les certificats « prix unique, couverture SOS seule » à relire par la Direction.
                OngletDef(
                    id: 'certconfirm',
                    libelle: 'Certificats à confirmer',
                    compte: tarCertificatsPrixUniqueSos(TarifsPoste.lire(c.magasin), _jour(c)).length,
                    construire: (_) => _OngletCertificatsAConfirmer(c: c)),
                OngletDef(id: 'produits', libelle: 'Produits', compte: produits.length, construire: (_) => _OngletProduits(c: c)),
                OngletDef(id: 'alertes', libelle: 'Alertes', compte: enAttente.length, construire: (_) => _OngletAlertes(c: c, peutDecider: peutDecider)),
                OngletDef(id: 'historique', libelle: 'Historique', construire: (_) => _OngletHistorique(c: c)),
              ],
            ),
          ]);
        });
  }
}

const _notePrestations =
    'Consultations, actes, hospitalisation (la journée par type de chambre), actes médico-infirmiers, gynéco-obstétrique et certificats. Le libellé de facturation est celui sur lequel les conventions d’assurance s’appuient pour leurs exclusions : il ne se change pas à la légère.';

// --- Un tableau de prestations (commun aux trois premiers onglets) ----------------------------------------------------------------------------

class _TableauPrestations extends StatelessWidget {
  const _TableauPrestations({required this.c, required this.lignes, required this.vide, this.avecCause = false, this.onglet = 'prestations', this.familleCreation});
  final ContexteEcran c;
  final List<Map<String, Object?>> lignes;
  final String vide;

  /// L'onglet « Sans prix » ajoute la CAUSE : jamais tarifé, tarif non validé, variante de grille, prestation distincte à valider…
  final bool avecCause;

  /// L'onglet qui porte le tableau (clé de sa commande « Nouvelle prestation ») et la catégorie que la création y propose d'office (Analyses : LABO, Imagerie : IMAGERIE…).
  final String onglet;
  final String? familleCreation;

  @override
  Widget build(BuildContext context) => TableauSigh(
        lignes: trierPar(lignes, (r) => r['code']),
        taillePage: 15,
        nomExport: 'tarifs-et-prix',
        // « Nouvelle prestation » dans la barre du tableau de CHAQUE onglet de prestations (Direction, 08/12/2026), création adaptée à l'onglet. ABSENTE sans le droit d'éditer.
        actions: [
          if (c.droit.editer)
            BoutonSigh(
                key: Key('cft:nouvelle:$onglet'),
                libelle: 'Nouvelle prestation',
                icone: LucideIcons.plus,
                taille: TailleBouton.sm,
                onPressed: () => _modaleProposition(context, c, null, creationInitiale: familleCreation == null ? null : {'famille': familleCreation})),
        ],
        // L'ARCHIVAGE EN MASSE (Direction, 08/12/2026, RG-14) : cases et « Archiver la sélection », la même garde que la commande de ligne ; ABSENT sans le droit d'archiver.
        archivage: ArchivageLot(
            collection: c.magasin.collection(tarCollectionTarifs),
            droit: c.droit.annuler,
            entite: 'prestation',
            entiteP: 'prestations',
            refuser: (f) => refusArchivagePrestation(c, f),
            archiver: effetArchivageAvecMotif(c.magasin.collection(tarCollectionTarifs))),
        // Famille, Secteur, En vigueur depuis et Version : MASQUÉES à l'ouverture dans tous les onglets (Direction, 08/12/2026). Les données restent en base ; le menu
        // « Colonnes » les remet à la demande.
        colonnesMasquees: const ['famille', 'secteur', 'depuis', 'version'],
        messageVide: vide,
        filtres: [
          FiltreTableau(nom: 'etat', libelle: 'État du prix', options: [for (final e in _etatsPrix) OptionChamp(e)]),
          FiltreTableau(nom: 'couverture', libelle: 'Couverture', options: const [OptionChamp('Toutes compagnies'), OptionChamp('SOS seule'), OptionChamp('Non couvert')]),
          FiltreTableau(nom: 'prefixeCode', libelle: 'Code', options: [for (final x in {for (final l in lignes) '${l['prefixeCode']}'}.toList()..sort()) OptionChamp(x)]),
          FiltreTableau(nom: 'secteurFiltre', libelle: 'Service', options: [for (final x in {for (final l in lignes) '${l['secteurFiltre']}'}.toList()..sort()) OptionChamp(x)]),
          FiltreTableau(nom: 'familleFiltre', libelle: 'Catégorie', options: [for (final x in {for (final l in lignes) '${l['familleFiltre']}'}.toList()..sort()) OptionChamp(x)]),
          FiltreTableau(nom: 'groupeTaxeFiltre', libelle: 'Groupe de taxe', options: [
            const OptionChamp(texteGroupeTaxeVide),
            for (final g in groupesTaxeEnVigueur(c.magasin, c.aujourdhui)) OptionChamp(g.code),
          ]),
        ],
        colonnes: [
          ColonneTableau(cle: 'code', libelle: 'Code', sansCoupure: true, texte: (r) => '${r['code']}', rendu: (_, r) => cfaCode(r['code'])),
          const ColonneTableau(cle: 'libelle', libelle: 'Libellé de facturation'),
          ColonneTableau(cle: 'famille', libelle: 'Famille', texte: (r) => _libelleFamille(r['famille'])),
          ColonneTableau(
              cle: 'secteur',
              libelle: 'Secteur',
              texte: (r) => '${r['secteur'] ?? 'Non renseigné'}',
              rendu: (_, r) => r['secteur'] == null || r['secteur'] == ''
                  ? const Text('Non renseigné', style: TextStyle(fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic, color: JetonsShell.slate400))
                  : Text('${r['secteur']}')),
          ColonneTableau(
              cle: 'na',
              libelle: 'Prix non assuré',
              droite: true,
              valeur: (r) => r['na'] ?? -1,
              texte: (r) => r['na'] == null ? 'à valider' : money(r['na'], avecDevise: false),
              rendu: (_, r) => r['na'] == null
                  ? const Text('à valider', style: TextStyle(fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic, color: JetonsShell.danger600))
                  : Text(money(r['na'], avecDevise: false), style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: JetonsShell.slate700))),
          ColonneTableau(cle: 'pa', libelle: 'Prix assuré', droite: true, texte: _texteAssure, rendu: (_, r) => _celluleAssure(r)),
          const ColonneTableau(cle: 'couverture', libelle: 'Couverture'),
          ColonneTableau(
              cle: 'depuis',
              libelle: 'En vigueur depuis',
              sansCoupure: true,
              texte: (r) => r['version'] == null ? '' : (r['depuis'] != null ? dateFR(DateTime.parse('${r['depuis']}')) : 'L’origine')),
          ColonneTableau(cle: 'version', libelle: 'Version', droite: true, texte: (r) => r['version'] == null ? '' : 'v${r['version']}'),
          ColonneTableau(cle: 'etat', libelle: 'État', texte: (r) => '${r['etat']}', rendu: (_, r) => _badgeEtat(r)),
          ColonneTableau(cle: 'groupeTaxe', libelle: 'Groupe de taxe', texte: (r) => texteGroupeTaxe(r['groupeTaxe']), rendu: (_, r) => celluleGroupeTaxe(r['groupeTaxe'])),
          ColonneTableau(cle: 'centreCout', libelle: 'Centre de coût', texte: (r) => _libelleCentre(c, r['centreCout'])),
          const ColonneTableau(cle: 'remboursable', libelle: 'Remboursable (M9)'),
          if (avecCause) ColonneTableau(cle: 'cause', libelle: 'Cause', texte: (r) => '${r['cause'] ?? ''}'),
        ],
        actionsLigne: (ctx, r) {
          // AJ (16/11/2026) : l'indication « sans prix » est vue de TOUS (colonne, badge d'état, onglet, relevé : aucune n'est gardée par un droit) ; la commande « Tarifer »
          // d'une prestation SANS PRIX est réservée au GESTE de décider un prix (matrice, jamais un rôle en dur) : absente sans lui.
          final sansPrix = r['etat'] == 'Sans prix en vigueur';
          final peutTarifer = sansPrix && _tarifs(c).peutDecider;
          return [
            BoutonIcone(icone: LucideIcons.eye, libelle: 'Consulter', onPressed: () => _tiroirPrestation(ctx, c, r)),
            // « Modifier » (Direction, 08/12/2026) : corriger la fiche de la prestation, HORS prix (le prix se change par sa voie versionnée). ABSENT sans le droit d'éditer.
            if (c.droit.editer) BoutonIcone(key: Key('cft:modifier:${r['code']}'), icone: LucideIcons.squarePen, libelle: 'Modifier la prestation', onPressed: () => _modaleModifierPrestation(ctx, c, r)),
            // « Archiver » (RG-14, jamais supprimer) : ABSENT sans le droit d'archiver.
            if (c.droit.annuler) BoutonIcone(key: Key('cft:archiver:${r['code']}'), icone: LucideIcons.archive, libelle: 'Archiver la prestation', onPressed: () => _archiverPrestation(ctx, c, r)),
            if (peutTarifer) BoutonIcone(key: Key('cft:tarifer:${r['code']}'), icone: LucideIcons.tag, libelle: 'Tarifer', onPressed: () => _modaleProposition(ctx, c, r)),
            // « Proposer » est une commande d'ÉCRITURE : absente sans le droit d'éditer.
            if (c.droit.editer && !peutTarifer) BoutonIcone(icone: LucideIcons.pencil, libelle: 'Proposer un changement', onPressed: () => _modaleProposition(ctx, c, r)),
            // PRIX PROVISOIRE (valeur d'attente) : une prestation liée à un acte ou à une analyse se valide par la commande de sa famille ; les AUTRES (lignes du catalogue sans acte : actes de
            // la nomenclature, imagerie, certificats) n'en avaient aucune : elles ont « Valider le prix provisoire » (secteur et motif exigés). Absente sans le droit de décider un prix.
            ..._commandesValidation(ctx, c, r),
            // Le groupe de taxe DGI (Configuration v2, 07/12/2026) : absent sans le droit d'éditer.
            ...commandeGroupeTaxe(ctx, c, r['code'], titre: 'Groupe de taxe — ${r['libelle']}'),
            if (c.droit.editer)
              BoutonIcone(key: Key('cft:centre:${r['code']}'), icone: LucideIcons.chartPie, libelle: 'Centre de coût', onPressed: () => _modaleCentreCout(ctx, c, r)),
          ];
        },
      );
}

/// Les commandes de validation d'une ligne de prix : celle de la famille (acte, analyse) quand elle existe, sinon « Valider le prix provisoire » pour un prix provisoire.
List<Widget> _commandesValidation(BuildContext ctx, ContexteEcran c, Map<String, Object?> r) {
  final famille = _boutonValider(ctx, c, '${r['code']}');
  if (famille.isNotEmpty) return famille;
  if (r['etat'] == 'Provisoire' && _tarifs(c).peutDecider) {
    return [BoutonIcone(key: Key('cft:valider:${r['code']}'), icone: LucideIcons.shieldCheck, libelle: 'Valider le prix provisoire', onPressed: () => _modaleValiderProvisoire(ctx, c, r))];
  }
  return const [];
}

/// La commande « Valider » des familles « Tarifs des actes » et « Tarifs des analyses » : l'élément de la fiche de lecture qui porte encore son marquage « tarif d'attente ».
List<Widget> _boutonValider(BuildContext ctx, ContexteEcran c, String code) {
  final h = TarifsPoste.lire(c.magasin);
  final p = h.parCode[code];
  if (p == null) return const [];
  final vp = ValidationPoste(c);
  for (final x in [('actes', p['codeActe']), ('analyses', p['codeAnalyse'])]) {
    if (x.$2 == null) continue;
    final fiche = c.magasin.collection(x.$1).actives.where((f) => f['code'] == x.$2).firstOrNull;
    if (fiche == null) continue;
    final e = vp.etat(x.$1, fiche['id']);
    if (e != null && e.enAttente) return vp.boutons(ctx, x.$1, fiche['id']);
  }
  return const [];
}

// --- Les onglets -------------------------------------------------------------------------------------------------------------------------------

class _OngletPrestations extends StatelessWidget {
  const _OngletPrestations({required this.c, required this.familles, required this.note, required this.vide});
  final ContexteEcran c;
  final List<String> familles;
  final String note;
  final String vide;

  @override
  Widget build(BuildContext context) {
    // Les certificats sont une famille de ce tableau (couverture « SOS seule » lue de la grille) ; les types de pièce qui n'ont AUCUNE prestation au catalogue sont NOMMÉS.
    // Image 183 (25/11/2026) : catalogue « Tarifs et prix » vide, aucun bandeau (rien à comparer).
    final sansTarif = familles.contains('CERTIFICAT')
        ? cfaNoteSansTarif(c.magasin.collection('typesPiece').actives, codesCatalogue: TarifsPoste.lire(c.magasin).parCode.keys.toSet())
        : null;
    final lignes = _lignes(c, (p) => familles.contains(p['famille']));
    return cfaPile([
      NoteSigh(note),
      if (sansTarif != null) NoteSigh(sansTarif, ton: TonSigh.attention, icone: LucideIcons.triangleAlert),
      // LA RÉVISION PAR LOT (Configuration v2, 07/12/2026) : commande d'écriture, ABSENTE sans le droit d'éditer ; elle dépose des propositions datées (jamais une réécriture).
      if (c.droit.editer && lignes.isNotEmpty)
        Align(
            alignment: Alignment.centerLeft,
            child: BoutonSigh(
                key: const Key('cft:revision-lot'),
                libelle: 'Réviser les prix par lot',
                icone: LucideIcons.percent,
                variante: VarianteBouton.secondaire,
                onPressed: () => _modaleRevisionLot(context, c, lignes))),
      _TableauPrestations(c: c, lignes: lignes, vide: vide, onglet: 'prestations'),
    ], espace: 12);
  }
}

class _OngletAnalyses extends StatelessWidget {
  const _OngletAnalyses({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) {
    final h = TarifsPoste.lire(c.magasin);
    final sansGrille = [for (final p in h.tarifs) if (p['codeAnalyse'] != null && p['codeGrille'] == null) '${p['code']}'];
    final sansAnalyse = [for (final p in h.tarifs) if (p['famille'] == 'LABO' && p['codeGrille'] != null && p['codeAnalyse'] == null && p['codeActe'] == null) '${p['code']}'];
    return cfaPile([
      const NoteSigh(
          'Le prix des analyses se propose et se décide ici. La désignation, l’échantillon, le délai et le modèle de résultat restent au catalogue des analyses du laboratoire. Aucune grille imprimée n’a été remise : les prix de départ sont ceux facturés aujourd’hui, marqués « provisoire » ; un nouveau prix se propose ici (onglet Alertes) et ne change rien tant que la décision n’est pas Oui.'),
      if (sansGrille.isNotEmpty || sansAnalyse.isNotEmpty)
        NoteSigh(
            'Écarts entre les sources. ${sansGrille.length} analyse(s) n’ont aucune ligne de grille de même libellé (${sansGrille.join(', ')}) : un seul prix, celui de la caisse. ${sansAnalyse.length} ligne(s) de grille LABO n’ont pas d’analyse (${sansAnalyse.isEmpty ? 'aucune' : sansAnalyse.join(', ')}).',
            ton: TonSigh.attention,
            icone: LucideIcons.scale),
      Align(
          alignment: Alignment.centerLeft,
          child: BoutonSigh(
              libelle: 'Ouvrir le catalogue des analyses',
              icone: LucideIcons.listChecks,
              variante: VarianteBouton.secondaire,
              onPressed: () => c.aller('m5-catalogue'))),
      _TableauPrestations(c: c, lignes: _lignes(c, (p) => p['famille'] == 'LABO'), vide: 'Aucune analyse.', onglet: 'analyses', familleCreation: 'LABO'),
    ], espace: 12);
  }
}

/// L'onglet « Sans prix » : les prestations dont AUCUN prix n'est en vigueur (une analyse créée au catalogue y arrive d'elle-même). Elles ne se facturent pas (refus nommé « tarif à valider »,
/// jamais un zéro) ; la DAF les tarife ici par le circuit ordinaire : « Proposer un changement », puis Oui ou Non.
class _OngletSansPrix extends StatelessWidget {
  const _OngletSansPrix({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) => cfaPile([
        _ReleveCauses(c: c),
        _TableauPrestations(
            c: c,
            avecCause: true,
            onglet: 'sansprix',
            lignes: _lignes(c, (p) => tarCauseSansPrix(TarifsPoste.lire(c.magasin), p, _jour(c)) != null),
            vide: 'Aucune prestation sans prix : tout ce qui se prescrit a un prix en vigueur.'),
      ], espace: 12);
}

/// LE RELEVÉ PAR CAUSE (décision du 16/11/2026) : combien de codes n'ont pas de prix en vigueur, et POURQUOI. Calculé à chaque affichage sur le référentiel et sur les codes des listes (actes, analyses, grille,
/// imagerie) : rien n'est valorisé ici, le relevé dit seulement ce qui reste à décider. Les codes qu'aucune prestation du référentiel ne porte sont comptés à part.
class _ReleveCauses extends StatelessWidget {
  const _ReleveCauses({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) {
    final m = c.magasin;
    final r = tarMesurerSansPrix(TarifsPoste.lire(m), _jour(c), codesDeListes: {
      'actes': [for (final f in m.collection('actes').actives) '${f['code'] ?? ''}'],
      'analyses': [for (final f in m.collection('analyses').actives) '${f['code'] ?? ''}'],
      'catalogueTarifs': [for (final f in m.collection('catalogueTarifs').actives) '${f['code'] ?? ''}'],
      'examensImagerie': [for (final f in m.collection('examensImagerie').actives) '${f['tarifCode'] ?? f['code'] ?? ''}'],
    });
    return CarteSigh(
        titre: 'Relevé par cause : ${r.sansPrix} code(s) sans prix sur ${r.prestations} prestations',
        child: Column(key: const Key('cft:releve-causes'), crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final e in tarCausesSansPrix.entries)
            Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text('${r.nombre(e.key)} · ${e.value}',
                    style: TextStyle(fontSize: 13, height: 18 / 13, color: r.nombre(e.key) > 0 ? JetonsShell.slate700 : JetonsShell.slate400))),
        ]));
  }
}

/// Q19 : les certificats à PRIX UNIQUE couverts par SOS seule, listés pour relecture. Chaque ligne porte la mention « à valider par la Direction » : l'écran ne confirme rien, il montre ce qui reste à confirmer.
class _OngletCertificatsAConfirmer extends StatelessWidget {
  const _OngletCertificatsAConfirmer({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) {
    final codes = {for (final p in tarCertificatsPrixUniqueSos(TarifsPoste.lire(c.magasin), _jour(c))) '${p['code']}'};
    return cfaPile([
      const NoteSigh(
          'Certificats dont le prix est le même pour tous et que SOS seule couvre : à relire ligne par ligne et À VALIDER PAR LA DIRECTION. La liste ne confirme rien et ne change aucun prix ; une correction se propose par « Proposer un changement » (Oui ou Non).',
          ton: TonSigh.attention,
          icone: LucideIcons.triangleAlert),
      _TableauPrestations(c: c, lignes: _lignes(c, (p) => codes.contains('${p['code']}')), vide: 'Aucun certificat à prix unique couvert par SOS seule.', onglet: 'certconfirm', familleCreation: 'CERTIFICAT'),
    ], espace: 12);
  }
}

class _OngletImagerie extends StatelessWidget {
  const _OngletImagerie({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) => cfaPile([
        const NoteSigh(
            'Les prix des examens d’imagerie. Le modèle de compte rendu (variables, modalités) reste au catalogue de l’imagerie. Les tarifs d’attente sont marqués « provisoire » tant que la Direction ne les a pas arrêtés.',
            icone: LucideIcons.scanLine),
        Align(
            alignment: Alignment.centerLeft,
            child: BoutonSigh(
                libelle: 'Ouvrir le catalogue de l’imagerie',
                icone: LucideIcons.scanLine,
                variante: VarianteBouton.secondaire,
                onPressed: () => c.aller('cfg-imagerie-catalogue'))),
        _TableauPrestations(c: c, lignes: _lignes(c, (p) => p['famille'] == 'IMAGERIE'), vide: 'Aucun examen d’imagerie.', onglet: 'imagerie', familleCreation: 'IMAGERIE'),
      ], espace: 12);
}

class _OngletProduits extends StatelessWidget {
  const _OngletProduits({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) {
    final produits = c.magasin.collection('produits').actives;
    final peutOuvrir = c.donnees?.matrice.peutVoir(c.role, 'm6-produits') ?? false;
    String categorie(Object? id) {
      for (final k in categoriesProduit) {
        if (k.id == id) return k.label;
      }
      return '$id';
    }

    return cfaPile([
      const NoteSigh(
          'Lecture seule. Un médicament se facture au prix d’achat, sans marge. Son prix se modifie au référentiel des produits, avec le prix d’achat qui le fonde.',
          icone: LucideIcons.pill),
      if (peutOuvrir)
        Align(
            alignment: Alignment.centerLeft,
            child: BoutonSigh(
                libelle: 'Ouvrir le référentiel des produits',
                icone: LucideIcons.pill,
                variante: VarianteBouton.secondaire,
                onPressed: () => c.aller('m6-produits'))),
      TableauSigh(
        lignes: produits,
        taillePage: 15,
        triInitial: 'designation',
        nomExport: 'produits-lecture',
        filtres: [FiltreTableau(nom: 'categorie', libelle: 'Catégorie', options: [for (final k in categoriesProduit) OptionChamp(k.id, k.label)])],
        colonnes: [
          ColonneTableau(cle: 'code', libelle: 'Code', sansCoupure: true, texte: (p) => '${p['code'] ?? ''}', rendu: (_, p) => cfaCode(p['code'])),
          const ColonneTableau(cle: 'designation', libelle: 'Désignation'),
          ColonneTableau(cle: 'categorie', libelle: 'Catégorie', texte: (p) => categorie(p['categorie'])),
          ColonneTableau(
              cle: 'prixAchat',
              libelle: 'Prix d’achat',
              droite: true,
              valeur: (p) => achatDuJour(c, p),
              texte: (p) => aValoriser(c, p) ? 'À valoriser' : _argent(achatDuJour(c, p))),
          ColonneTableau(
              cle: 'prixVente',
              libelle: 'Prix de vente',
              droite: true,
              valeur: (p) => venteDuJour(c, p),
              texte: (p) => aValoriser(c, p) ? 'À valoriser' : _argent(venteDuJour(c, p)),
              rendu: (_, p) => Text(aValoriser(c, p) ? 'À valoriser' : _argent(venteDuJour(c, p)),
                  style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: JetonsShell.slate700))),
          ColonneTableau(
              cle: 'marge',
              libelle: 'Marge',
              droite: true,
              valeur: (p) => aValoriser(c, p) ? null : nombreOuZero(venteDuJour(c, p)) - nombreOuZero(achatDuJour(c, p)),
              texte: (p) => aValoriser(c, p)
                  ? '—'
                  : nombreOuZero(venteDuJour(c, p)) - nombreOuZero(achatDuJour(c, p)) == 0
                      ? 'Sans marge'
                      : money(nombreOuZero(venteDuJour(c, p)) - nombreOuZero(achatDuJour(c, p)), avecDevise: false),
              rendu: (_, p) {
                if (aValoriser(c, p)) return Text('—', style: TextStyle(fontSize: 14, height: 20 / 14, color: JetonsShell.slate300));
                final mg = nombreOuZero(venteDuJour(c, p)) - nombreOuZero(achatDuJour(c, p));
                return mg == 0
                    ? const BadgeSigh('Sans marge', ton: TonSigh.succes)
                    : Text(money(mg, avecDevise: false), style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: JetonsShell.warning600));
              }),
        ],
      ),
    ], espace: 12);
  }
}

// --- Les alertes : les changements en attente de Oui ou Non ------------------------------------------------------------------------------------

/// La comparaison LIGNE À LIGNE des propositions : ancien et nouveau prix, variation, colonne assurée, date d'effet, pièces des 30 derniers jours.
List<Map<String, Object?>> _comparaison(ContexteEcran c, List<Map<String, Object?>> versions) {
  final h = TarifsPoste.lire(c.magasin);
  final jour = _jour(c);
  final pieces = TarifsPoste.pieces(c.magasin);
  String assure(String? etat, Object? montant, {bool courant = false}) => switch (etat) {
        'nc' => 'NON COUVERT',
        'unique' => 'prix unique',
        'montant' => money(montant, avecDevise: false),
        _ => courant ? 'Sans prix' : 'à valider',
      };
  return [
    for (final v in versions)
      () {
        final p = h.parCode['${v['code']}'] ?? const <String, Object?>{};
        final s = p.isEmpty ? null : h.instantane(p, (v['dateEffet'] as String?) ?? jour);
        return <String, Object?>{
          'v': v,
          'id': v['id'],
          'code': v['code'],
          'libelle': p['libelle'] ?? v['code'],
          'actuelNA': s?.na,
          'propose': v['etatNonAssure'] == 'manquant' ? null : v['prixNonAssure'],
          'pct': tarVariationPct(h, v, jour),
          'actuelA': s == null ? 'Sans prix' : assure(s.etatAssure, s.pa),
          'proposeA': assure('${v['etatAssure']}', v['prixAssure']),
          'pieces': p.isEmpty ? 0 : tarPiecesRecentes(p, 30, pieces, aujourdhui: jour),
        };
      }()
  ];
}

String _texteVariation(Object? pct) {
  if (pct == null) return 'non comparable';
  final x = pct as num;
  final t = x.toString().replaceAll('.', ',');
  return '${x > 0 ? '+' : ''}${t.endsWith(',0') ? t.substring(0, t.length - 2) : t} %';
}

class _OngletAlertes extends StatefulWidget {
  const _OngletAlertes({required this.c, required this.peutDecider});
  final ContexteEcran c;
  final bool peutDecider;

  @override
  State<_OngletAlertes> createState() => _EtatAlertes();
}

class _EtatAlertes extends State<_OngletAlertes> {
  final GlobalKey<TableauSighState> _tableau = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final h = TarifsPoste.lire(c.magasin);
    final enAttente = [for (final v in h.versions) if (v['statut'] == 'propose') v];
    final cmp = _comparaison(c, enAttente);
    final lignes = [
      for (final r in cmp)
        () {
          final v = r['v'] as Map<String, Object?>;
          return <String, Object?>{
            ...r,
            'lot': _libelleOrigine[v['origine']] ?? v['origine'],
            'dateEffet': v['dateEffet'] ?? '',
            'par': v['proposePar'] ?? '',
            'motif': v['motif'] ?? '',
          };
        }()
    ];
    return cfaPile([
      if (widget.peutDecider && enAttente.isNotEmpty)
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
          BoutonSigh(
              libelle: 'Oui à tout',
              icone: LucideIcons.checkCheck,
              variante: VarianteBouton.secondaire,
              onPressed: () {
                final choisies = _tableau.currentState?.lignesFiltrees ?? lignes;
                if (choisies.isEmpty) {
                  ToastsSigh.afficher(context, 'Aucune proposition affichée.', type: TypeToast.attention);
                  return;
                }
                _ouiATout(context, c, [for (final r in choisies) r['v'] as Map<String, Object?>]);
              }),
          const Text('Porte sur les lignes affichées (filtres et recherche compris) ; la comparaison ligne à ligne s’affiche avant toute acceptation en bloc.',
              style: TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
        ]),
      NoteSigh(
          'Chaque ligne est un changement de prix en attente : l’ancien prix reste en vigueur, le nouveau ne s’applique qu’après le Oui, à sa date d’effet. Un Non exige son motif. '
          '${widget.peutDecider ? 'Vous pouvez décider.' : 'Décider revient à ${tarProfilsDatePassee(_tarifs(widget.c).profilsDecider)} : vous lisez les propositions sans les trancher.'}',
          ton: TonSigh.attention,
          icone: LucideIcons.hourglass),
      TableauSigh(
        key: _tableau,
        lignes: lignes,
        taillePage: 15,
        nomExport: 'prix-en-attente',
        messageVide: 'Aucun changement de prix en attente.',
        filtres: [FiltreTableau(nom: 'lot', libelle: 'Origine', options: [for (final o in _libelleOrigine.values) OptionChamp(o)])],
        colonnes: [
          ColonneTableau(cle: 'code', libelle: 'Code', sansCoupure: true, texte: (r) => '${r['code']}', rendu: (_, r) => cfaCode(r['code'])),
          const ColonneTableau(cle: 'libelle', libelle: 'Prestation'),
          ColonneTableau(cle: 'actuelNA', libelle: 'Non assuré en vigueur', droite: true, texte: (r) => _argent(r['actuelNA'])),
          ColonneTableau(
              cle: 'propose',
              libelle: 'Non assuré proposé',
              droite: true,
              texte: (r) => _argent(r['propose']),
              rendu: (_, r) => Text(_argent(r['propose']), style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: JetonsShell.slate700))),
          ColonneTableau(cle: 'pct', libelle: 'Variation', droite: true, texte: (r) => _texteVariation(r['pct'])),
          ColonneTableau(cle: 'proposeA', libelle: 'Assuré proposé', droite: true),
          ColonneTableau(
              cle: 'dateEffet',
              libelle: 'Date d’effet',
              sansCoupure: true,
              texte: (r) => r['dateEffet'] == '' ? 'à fixer au Oui' : dateFR(DateTime.parse('${r['dateEffet']}')),
              rendu: (_, r) => r['dateEffet'] == ''
                  ? const Text('à fixer au Oui', style: TextStyle(fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic, color: JetonsShell.slate500))
                  : Text(dateFR(DateTime.parse('${r['dateEffet']}')))),
          ColonneTableau(
              cle: 'pieces',
              libelle: 'Pièces (30 jours)',
              droite: true,
              texte: (r) => nombre(r['pieces']),
              rendu: (_, r) => Tooltip(
                  message: 'Pièces de vente portant cette prestation sur les trente derniers jours : ce que le changement touchera', child: Text(nombre(r['pieces'])))),
          const ColonneTableau(cle: 'lot', libelle: 'Origine'),
          const ColonneTableau(cle: 'par', libelle: 'Proposée par'),
          ColonneTableau(
              cle: 'motif',
              libelle: 'Motif',
              texte: (r) => '${r['motif']}',
              rendu: (_, r) => Text('${r['motif']}'.length > 90 ? '${'${r['motif']}'.substring(0, 90)}…' : '${r['motif']}',
                  style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate600))),
        ],
        // Les boutons Oui et Non sont ABSENTS hors de la liste de rôles de la famille ; le moteur refuse de toute façon.
        actionsLigne: (ctx, r) => !widget.peutDecider
            ? const []
            : [
                BoutonSigh(libelle: 'Oui', icone: LucideIcons.check, taille: TailleBouton.sm, onPressed: () => _decider(ctx, c, r['v'] as Map<String, Object?>, 'oui')),
                BoutonSigh(
                    libelle: 'Non', icone: LucideIcons.x, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _decider(ctx, c, r['v'] as Map<String, Object?>, 'non')),
              ],
      ),
    ], espace: 12);
  }
}

// --- L'historique ------------------------------------------------------------------------------------------------------------------------------

class _OngletHistorique extends StatefulWidget {
  const _OngletHistorique({required this.c});
  final ContexteEcran c;

  @override
  State<_OngletHistorique> createState() => _EtatHistorique();
}

class _EtatHistorique extends State<_OngletHistorique> {
  late final ControleurFormulaire _choix;

  @override
  void initState() {
    super.initState();
    final h = TarifsPoste.lire(widget.c.magasin);
    _choix = ControleurFormulaire([
      ChampDef(
          nom: 'code',
          libelle: 'Prestation',
          type: TypeChamp.select,
          col: ColChamp.plein,
          indicatif: 'Choisir une prestation',
          options: [
            for (final p in trierPar([for (final p in h.tarifs) if (p['statut'] != 'archive') p], (p) => p['code'])) OptionChamp('${p['code']}', '${p['code']} : ${p['libelle']}')
          ]),
    ]);
  }

  @override
  void dispose() {
    _choix.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => cfaPile([
        const NoteSigh('Toutes les versions d’un prix, y compris les propositions refusées ou retirées : l’historique ne vit pas au journal d’audit, qui est plafonné.', icone: LucideIcons.history),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 576), child: FormulaireSigh(controleur: _choix)),
        ListenableBuilder(
            listenable: _choix,
            builder: (_, __) {
              final code = '${_choix['code'] ?? ''}';
              return code.isEmpty ? const SizedBox.shrink() : _BlocHistorique(c: widget.c, code: code);
            }),
      ], espace: 12);
}

String _colonneAssure(Map<String, Object?> v) => switch (v['etatAssure']) {
      'nc' => 'NON COUVERT',
      'manquant' => 'à valider',
      'unique' => 'prix unique',
      _ => money(v['prixAssure'], avecDevise: false),
    };

/// L'historique d'un prix : toutes les versions, la comparaison de deux d'entre elles.
class _BlocHistorique extends StatefulWidget {
  const _BlocHistorique({required this.c, required this.code});
  final ContexteEcran c;
  final String code;

  @override
  State<_BlocHistorique> createState() => _EtatBloc();
}

class _EtatBloc extends State<_BlocHistorique> {
  int? _a, _b;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final h = TarifsPoste.lire(c.magasin);
    final vs = h.versionsDe(widget.code);
    if (vs.isEmpty) return const NoteSigh('Aucune version de prix pour cette prestation.');
    final jour = _jour(c);
    final enVigueur = h.enVigueur(widget.code, jour);
    BadgeSigh etat(Map<String, Object?> v) {
      if (v['statut'] == 'propose') return const BadgeSigh('Proposée', ton: TonSigh.attention);
      if (v['statut'] == 'refuse') return const BadgeSigh('Refusée', ton: TonSigh.danger);
      if (v['statut'] == 'retire') return const BadgeSigh('Retirée', ton: TonSigh.neutre);
      if (enVigueur != null && enVigueur['id'] == v['id']) return const BadgeSigh('En vigueur', ton: TonSigh.succes);
      if (v['dateEffet'] != null && '${v['dateEffet']}'.compareTo(jour) > 0) return const BadgeSigh('À venir', ton: TonSigh.info);
      return const BadgeSigh('Remplacée', ton: TonSigh.neutre);
    }

    String na(Map<String, Object?> v) => _argent(v['etatNonAssure'] == 'manquant' ? null : v['prixNonAssure']);
    final liste = vs.reversed.toList();
    final a = vs.firstWhere((v) => v['version'] == (_a ?? (vs.length > 1 ? vs[vs.length - 2]['version'] : vs.last['version'])), orElse: () => vs.first);
    final b = vs.firstWhere((v) => v['version'] == (_b ?? vs.last['version']), orElse: () => vs.last);
    String ecart(num? x, num? y) {
      if (x == null || y == null) return 'non comparable';
      final d = y - x;
      return '${d >= 0 ? '+' : ''}${money(d, avecDevise: false)}${x != 0 ? ' (${_texteVariation(((d / x) * 1000).roundToDouble() / 10).replaceAll(' %', '')} %)' : ''}';
    }

    num? nv(Map<String, Object?> v) => v['etatNonAssure'] == 'manquant' ? null : v['prixNonAssure'] as num?;
    return cfaPile([
      TableauSigh(
        lignes: liste,
        recherche: false,
        taillePage: 20,
        nomExport: 'historique-prix-${widget.code}',
        // Lisible sans colonnes tronquées (Direction, 08/12/2026) : « Proposée par » et « Origine » se remettent par « Colonnes » ; « Décidée par » reste visible.
        colonnesMasquees: const ['proposePar', 'origine'],
        colonnes: [
          const ColonneTableau(cle: 'version', libelle: 'Version', droite: true, sansCoupure: true),
          ColonneTableau(
              cle: 'dateEffet',
              libelle: 'Date d’effet',
              sansCoupure: true,
              texte: (v) => v['dateEffet'] != null ? dateFR(DateTime.parse('${v['dateEffet']}')) : (v['aDater'] == true ? 'à fixer à la décision' : 'Depuis l’origine')),
          ColonneTableau(cle: 'prixNonAssure', libelle: 'Non assuré', droite: true, texte: na),
          ColonneTableau(cle: 'prixAssure', libelle: 'Assuré', droite: true, texte: _colonneAssure),
          ColonneTableau(cle: 'statut', libelle: 'Statut', texte: (v) => '${v['statut']}', rendu: (_, v) => etat(v)),
          ColonneTableau(cle: 'origine', libelle: 'Origine', texte: (v) => _libelleOrigine[v['origine']] ?? '${v['origine'] ?? 'Non renseigné'}'),
          ColonneTableau(
              cle: 'proposePar',
              libelle: 'Proposée par',
              texte: (v) => v['proposePar'] != null ? '${v['proposePar']}${v['proposeLe'] != null ? ' le ${dateFR(DateTime.parse('${v['proposeLe']}'))}' : ''}' : 'Non renseigné'),
          ColonneTableau(
              cle: 'decidePar',
              libelle: 'Décidée par',
              texte: (v) => v['decidePar'] != null
                  ? '${v['decidePar']}${v['roleDecision'] != null ? ' (${v['roleDecision']})' : ''}${v['decideLe'] != null ? ' le ${dateFR(DateTime.parse('${v['decideLe']}'))}' : ''}'
                  : (v['statut'] == 'propose' ? 'En attente' : 'Non renseigné')),
          ColonneTableau(cle: 'motif', libelle: 'Motif', texte: (v) => v['motifDecision'] != null ? '${v['motif']} / ${v['motifDecision']}' : '${v['motif'] ?? 'Non renseigné'}'),
        ],
      ),
      if (vs.length > 1)
        CarteSigh(
            titre: 'Comparer deux versions',
            child: cfaPile([
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
                _SelectVersion(libelle: 'Version de départ', vs: vs, valeur: a['version'] as int, alChange: (x) => setState(() => _a = x)),
                const Text('vers', style: TextStyle(fontSize: 14, height: 20 / 14, color: JetonsShell.slate500)),
                _SelectVersion(libelle: 'Version comparée', vs: vs, valeur: b['version'] as int, alChange: (x) => setState(() => _b = x)),
              ]),
              DescListeSigh([
                ('Prix non assuré', '${na(a)} vers ${na(b)}'),
                ('Variation du non assuré', ecart(nv(a), nv(b))),
                ('Prix assuré', '${_colonneAssure(a)} vers ${_colonneAssure(b)}'),
                ('Variation de l’assuré', a['etatAssure'] == 'montant' && b['etatAssure'] == 'montant' ? ecart(a['prixAssure'] as num?, b['prixAssure'] as num?) : 'non comparable'),
              ]),
            ], espace: 12)),
    ], espace: 12);
  }
}

class _SelectVersion extends StatelessWidget {
  const _SelectVersion({required this.libelle, required this.vs, required this.valeur, required this.alChange});
  final String libelle;
  final List<Map<String, Object?>> vs;
  final int valeur;
  final ValueChanged<int> alChange;

  @override
  Widget build(BuildContext context) => SelecteurSigh(
      libelle: libelle,
      recherche: false,
      valeur: '$valeur',
      options: [
        for (final v in vs)
          OptionChamp('${v['version']}', 'Version ${v['version']}${v['dateEffet'] != null ? ' (${dateFR(DateTime.parse('${v['dateEffet']}'))})' : ''}'),
      ],
      surChange: (x) {
        final n = int.tryParse(x);
        if (n != null) alChange(n);
      });
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Les gestes : consulter, proposer, décider, tout accepter, imprimer
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'HISTORIQUE d'un prix, partout où un prix se lit (Direction, 01/12/2026 : analyses, consultations, imagerie, certificats, produits) : toutes les versions du code (en vigueur, remplacées, à venir,
/// proposées, refusées), la comparaison de deux d'entre elles. Une lecture, offerte à qui voit la ligne ; aucune version ne se réécrit, un prix qui change ajoute une version datée.
void ouvrirHistoriquePrix(BuildContext ctx, ContexteEcran c, {required String code, String? titre}) => afficherTiroir<void>(ctx,
    titre: titre ?? 'Historique du prix $code',
    sousTitre: 'Toutes les versions du prix et leur comparaison',
    largeurMax: 768,
    corps: _BlocHistorique(c: c, code: code));

/// L'APERÇU D'UNE PRESTATION (refait le 08/12/2026, Direction : « non UX ») : un en-tête (code, libellé, état), une grille d'informations compacte sur trois colonnes, puis
/// l'historique des versions en tableau lisible (les colonnes secondaires se remettent par « Colonnes »). Famille et Secteur n'y figurent plus (comme au tableau, point du même jour).
void _tiroirPrestation(BuildContext ctx, ContexteEcran c, Map<String, Object?> r) => afficherTiroir<void>(ctx,
    titre: '${r['code']} : ${r['libelle']}',
    sousTitre: 'Fiche de la prestation et historique des prix',
    largeurMax: 1024,
    corps: cfaPile([
      Row(key: const Key('cft:apercu:entete'), crossAxisAlignment: CrossAxisAlignment.center, children: [
        cfaCode(r['code']),
        const SizedBox(width: 12),
        Expanded(
            child: Text('${r['libelle']}',
                style: const TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, color: JetonsShell.slate800), overflow: TextOverflow.ellipsis, maxLines: 2)),
        const SizedBox(width: 12),
        _badgeEtat(r),
      ]),
      _GrilleInfos(key: const Key('cft:apercu:infos'), paires: [
        ('Prix non assuré', r['na'] == null ? 'à valider' : money(r['na'], avecDevise: false)),
        ('Prix assuré', _texteAssure(r)),
        ('Couverture', '${r['couverture']}'),
        ('Libellé de la grille', '${r['libelleGrille'] ?? ''}'.isEmpty ? 'Identique' : '${r['libelleGrille']}'),
        ('Autres codes', '${r['alias'] ?? ''}'.isEmpty ? 'Aucun' : '${r['alias']}'),
        ('Groupe de taxe DGI', texteGroupeTaxe(r['groupeTaxe'])),
        ('Centre de coût', _libelleCentre(c, r['centreCout'])),
        ('Remboursable (M9)', '${r['remboursable']}'),
        ('Origine du prix', '${r['source'] ?? 'Non renseigné'}'),
      ]),
      if ((r['attente'] as int) > 0)
        NoteSigh('${r['attente']} proposition(s) en attente pour cette prestation : le prix en vigueur ne change pas avant le Oui.', ton: TonSigh.attention, icone: LucideIcons.hourglass),
      CarteSigh(titre: 'Historique des versions', child: _BlocHistorique(c: c, code: '${r['code']}')),
    ], espace: 16));

/// Une grille d'informations compacte : trois colonnes dès 720 px, deux dès 480, une sinon ; libellé en petit, valeur dessous, sans hauteur démesurée.
class _GrilleInfos extends StatelessWidget {
  const _GrilleInfos({super.key, required this.paires});
  final List<(String, String)> paires;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        final n = b.maxWidth >= 720 ? 3 : (b.maxWidth >= 480 ? 2 : 1);
        final l = (b.maxWidth - 16 * (n - 1)) / n - 0.01;
        return Wrap(spacing: 16, runSpacing: 10, children: [
          for (final p in paires)
            SizedBox(
                width: l,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(p.$1, style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
                  const SizedBox(height: 2),
                  Text(p.$2, style: const TextStyle(fontSize: 14, height: 20 / 14, color: JetonsShell.slate800)),
                ])),
        ]);
      });
}

/// La grille imprimée porte les prestations AU PRIX EN VIGUEUR ; celles qui n'en ont pas ne s'impriment pas (jamais un zéro), mais le cartouche les COMPTE : une grille qui
/// se tait sur ce qui manque se lirait comme complète. Les prix « provisoires » (valeurs d'attente) sont comptés de même.
void _imprimerGrille(BuildContext ctx, ContexteEcran c, List<Map<String, Object?>> toutes, String titre) {
  final lignes = [for (final l in toutes) if (l['etat'] != 'Sans prix en vigueur') l];
  final sansPrix = toutes.length - lignes.length;
  final provisoires = lignes.where((l) => l['etat'] == 'Provisoire').length;
  cfaImprimer(ctx,
      titre: titre,
      sousTitre: 'Prix en vigueur au ${dateFR(c.aujourdhui)} : ${lignes.length} prestations',
      cartouche: [
        ('Prestations imprimées', nombre(lignes.length)),
        if (provisoires > 0) ('Prix à valider (provisoires)', nombre(provisoires)),
        if (sansPrix > 0) ('Sans prix en vigueur (non imprimées)', nombre(sansPrix)),
        ('Date d’édition', dateFR(c.aujourdhui)),
      ],
      blocs: [
        BlocTableau(TableauEtat(colonnes: [
          ColonneEtat(libelle: 'Code', valeur: (r) => r['code']),
          ColonneEtat(libelle: 'Libellé', valeur: (r) => r['libelle']),
          ColonneEtat(libelle: 'Non assuré', droite: true, valeur: (r) => _argent(r['na'])),
          ColonneEtat(libelle: 'Assuré', droite: true, valeur: (r) => r['etatAssure'] == 'nc' ? 'NON COUVERT' : (r['etatAssure'] == 'unique' ? 'prix unique' : _argent(r['pa']))),
          ColonneEtat(libelle: 'Version', droite: true, valeur: (r) => r['version'] == null ? '' : '${r['version']}'),
        ], lignes: lignes)),
      ],
      signatures: const [cfaSignDa, Signature('La Direction', qualite: PaiQualite.direction)]);
}

/// La modale de proposition d'un changement de prix (ou, sans [ligne], d'une nouvelle prestation).
// --- Secteur et validation d'un prix provisoire (Direction, 20/11/2026) --------------------------------------------------------------------------

/// Les secteurs de prestation que les données portent déjà (prestations et actes) : AUCUNE liste en dur. Sert de choix au champ « Secteur » des modales.
List<String> _secteursTarifs(ContexteEcran c) {
  final h = TarifsPoste.lire(c.magasin);
  final out = <String>{
    for (final p in h.tarifs)
      if ('${p['secteur'] ?? ''}'.trim().isNotEmpty) '${p['secteur']}'.trim(),
    for (final a in c.magasin.collection('actes').actives)
      if ('${a['secteur'] ?? ''}'.trim().isNotEmpty) '${a['secteur']}'.trim(),
  }.toList()
    ..sort();
  return out;
}

/// Le champ « Secteur » : OBLIGATOIRE dans la validation et dans la modification d'un prix. Une liste quand le référentiel en connaît, un texte sinon (première saisie).
ChampDef _champSecteur(ContexteEcran c, Object? courant, {bool requis = true, String libelle = 'Secteur', String? aideSpecifique}) {
  final options = _secteursTarifs(c);
  final actuel = '${courant ?? ''}'.trim();
  if (actuel.isNotEmpty && !options.contains(actuel)) options.add(actuel);
  final aide = aideSpecifique;
  return options.isEmpty
      ? ChampDef(nom: 'secteur', libelle: libelle, requis: requis, col: ColChamp.demi, aide: aide)
      : ChampDef(nom: 'secteur', libelle: libelle, type: TypeChamp.select, requis: requis, col: ColChamp.demi, aide: aide, options: [for (final o in options) OptionChamp(o, o)]);
}

/// Pose le secteur sur l'identité de la prestation et sur la fiche de lecture de son acte (la mère seule écrit : un fileul dépose sa demande, le secteur n'est alors pas posé ici).
/// Les spécialités actives dont la consultation n'a encore aucune prestation de prix (ni acte de consultation au répertoire, ni prestation ouverte pour elles).
List<Map<String, Object?>> _specialitesSansTarif(Magasin m) {
  final h = TarifsPoste.lire(m);
  return [
    for (final x in m.collection('specialites').actives)
      if ('${x['acteConsultation'] ?? ''}'.isEmpty && h.parCode['${x['codePrixConsultation'] ?? ''}'] == null) x,
  ];
}

/// Rattache la prestation [code] à la spécialité [specialite] (code) : la spécialité porte le lien, rien n'est ressaisi au répertoire.
void _rattacherSpecialite(ContexteEcran c, String code, String specialite) {
  if (specialite.isEmpty) return;
  final spec = c.magasin.collection('specialites').actives.where((x) => x['code'] == specialite).firstOrNull;
  if (spec == null) return;
  try {
    c.magasin.collection('specialites').mettreAJour(spec['id'], {'codePrixConsultation': code});
  } on EcritureRefusee {
    // Configuration tenue par la mère : le lien s'écrit là-bas.
  }
}

void _poserSecteur(ContexteEcran c, String code, String secteur) {
  final p = TarifsPoste.lire(c.magasin).parCode[code];
  if (p == null || secteur.trim().isEmpty) return;
  try {
    if ('${p['secteur'] ?? ''}' != secteur) c.magasin.collection('tarifs').mettreAJour(p['id'], {'secteur': secteur});
    final codeActe = p['codeActe'];
    if (codeActe != null) {
      for (final a in c.magasin.collection('actes').actives.where((f) => f['code'] == codeActe && '${f['secteur'] ?? ''}' != secteur)) {
        c.magasin.collection('actes').mettreAJour(a['id'], {'secteur': secteur});
      }
    }
  } on EcritureRefusee {
    // Configuration tenue par la mère : le secteur ne s'écrit pas d'ici.
  }
}

/// « Valider » un prix PROVISOIRE (valeur d'attente) : confirme le prix en vigueur tel quel, en un geste tracé avec le rôle, motif et secteur obligatoires. C'est la décision « Oui » du moteur
/// des prix (le marquage « tarif d'attente » est levé par ce Oui), jamais une écriture à côté : les refus du moteur se disent à l'écran, nommés.
void _modaleValiderProvisoire(BuildContext ctx, ContexteEcran c, Map<String, Object?> ligne) {
  final h = TarifsPoste.lire(c.magasin);
  final p = h.parCode['${ligne['code']}'];
  final s = p == null ? null : h.instantane(p, _jour(c));
  if (p == null || s == null || s.na == null) {
    ToastsSigh.afficher(ctx, 'Cette prestation n’a pas de prix en vigueur : il n’y a rien à confirmer.',
        type: TypeToast.erreur, detail: 'Utilisez « Tarifer » ou « Proposer un changement » pour fixer son premier prix.');
    return;
  }
  final tarifs = _tarifs(c);
  final ctl = ControleurFormulaire([
    _champSecteur(c, p['secteur']),
    const ChampDef(nom: 'motif', libelle: 'Motif de la validation', type: TypeChamp.textarea, requis: true, col: ColChamp.plein, aide: 'Pourquoi ce prix est confirmé tel quel (grille reçue, accord de la Direction…).'),
  ], {
    if ('${p['secteur'] ?? ''}'.isNotEmpty) 'secteur': '${p['secteur']}',
  });
  afficherModale<void>(ctx,
      titre: 'Valider le prix provisoire',
      sousTitre: '${ligne['code']} : ${ligne['libelle']}',
      taille: TailleModale.sm,
      corps: cfaPile([
        NoteSigh(
            'Prix provisoire en vigueur : ${_argent(s.na)} non assuré'
            '${s.etatAssure == 'montant' ? ' et ${_argent(s.pa)} assuré' : ''}. La validation le confirme tel quel : il cesse d’être « à valider ». '
            'Les pièces déjà émises gardent leur prix. Pour le changer, utilisez « Proposer un changement ».',
            icone: LucideIcons.shieldCheck),
        FormulaireSigh(controleur: ctl),
      ], espace: 12),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            Builder(
                builder: (modale) => BoutonSigh(
                    key: Key('cft:valider-provisoire:${ligne['code']}'),
                    libelle: 'Valider',
                    icone: LucideIcons.shieldCheck,
                    onPressed: () {
                      final v = ctl.valider();
                      if (v == null) {
                        ToastsSigh.afficher(modale, 'Renseignez le secteur et le motif.', type: TypeToast.erreur, detail: 'Les deux sont obligatoires pour valider un prix.');
                        return;
                      }
                      final r = tarifs.proposer(DemandeProposition(
                          code: '${ligne['code']}',
                          prixNonAssure: s.na,
                          etatAssure: s.etatAssure,
                          prixAssure: s.pa,
                          dateEffet: _jour(c),
                          motif: '${v['motif']}',
                          datePassee: false,
                          valider: true,
                          confirmerProvisoire: true));
                      if (!r.ok) {
                        ToastsSigh.afficher(modale, r.refus!.motif, type: TypeToast.erreur, detail: r.refus!.geste);
                        return;
                      }
                      if (!r.depose) _poserSecteur(c, '${ligne['code']}', '${v['secteur']}');
                      fermer();
                      ToastsSigh.afficher(
                          ctx,
                          r.depose ? 'Demande déposée à la mère : elle valide le prix après avoir refait les contrôles.' : 'Prix confirmé : « ${ligne['libelle']} » n’est plus provisoire.',
                          type: TypeToast.succes,
                          detail: r.depose ? 'Ce poste ne peut pas écrire un prix (la mère seule écrit) ; le verdict revient ici.' : 'Validé par votre rôle, tracé au journal.');
                    }))
          ]);
}

/// « Valider les prix provisoires » : la validation EN LOT. DÉROGATION expresse de la Direction (21/11/2026) à « un geste = un élément » : le TABLEAU des prix provisoires, des cases, un motif
/// commun obligatoire et le secteur exigé quand il manque ; puis, pour chaque ligne cochée, la MÊME décision que « Valider le prix provisoire » (une version et une ligne de journal par prix,
/// rien d'écrasé ; chaque refus du moteur est nommé par ligne sans arrêter les autres). Un récapitulatif dit combien sont validés et pourquoi les autres sont refusés.
void _modaleValiderLot(BuildContext ctx, ContexteEcran c) {
  final tarifs = _tarifs(c);
  final prov = tarPrixProvisoires(TarifsPoste.lire(c.magasin), _jour(c));
  if (prov.isEmpty) {
    ToastsSigh.afficher(ctx, 'Aucun prix provisoire à valider.', type: TypeToast.attention, detail: 'Un prix absent se dit « à valider » : il se tarife par « Tarifer » ou « Proposer un changement ».');
    return;
  }
  final cochees = ValueNotifier<Set<String>>(<String>{});
  final ctl = ControleurFormulaire([
    if (prov.any((p) => p.secteur.isEmpty))
      _champSecteur(c, null, requis: false, libelle: 'Secteur des lignes qui n’en ont pas', aideSpecifique: 'Obligatoire dès qu’une ligne cochée n’a pas de secteur : il est posé sur ces lignes.'),
    const ChampDef(
        nom: 'motif',
        libelle: 'Motif de la validation',
        type: TypeChamp.textarea,
        requis: true,
        col: ColChamp.plein,
        aide: 'Écrit sur chacune des versions : pourquoi ces prix sont confirmés tels quels (grille reçue, accord de la Direction…).'),
  ], const {});
  const tete = TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, letterSpacing: 0.4, color: JetonsShell.slate500);
  Widget cel(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: w);
  afficherModale<void>(ctx,
      titre: 'Valider les prix provisoires',
      sousTitre: '${prov.length} prix provisoire(s) en vigueur',
      taille: TailleModale.xl,
      corps: Column(key: const Key('cft:lot'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const NoteSigh(
            'Cochez les prix à confirmer tels quels : ils cessent d’être « à valider ». Chaque prix coché passe par la décision ordinaire (une version et une ligne de journal PAR prix, rien n’est écrasé ; '
            'annulation possible par version). Les pièces déjà émises gardent leur prix. Une ligne que le moteur refuse est nommée sans arrêter les autres.',
            icone: LucideIcons.shieldCheck),
        const SizedBox(height: 12),
        ValueListenableBuilder<Set<String>>(
            valueListenable: cochees,
            builder: (_, choix, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    BoutonSigh(
                        key: const Key('cft:lot:tout-cocher'),
                        libelle: 'Tout cocher',
                        variante: VarianteBouton.secondaire,
                        onPressed: () => cochees.value = {for (final p in prov) p.code}),
                    BoutonSigh(key: const Key('cft:lot:tout-decocher'), libelle: 'Tout décocher', variante: VarianteBouton.secondaire, onPressed: () => cochees.value = <String>{}),
                    Text('${choix.length} coché(s) sur ${prov.length}', style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
                  ]),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 352),
                      child: SingleChildScrollView(
                          child: Table(
                        columnWidths: const {0: FixedColumnWidth(48), 1: FlexColumnWidth(1.2), 2: FlexColumnWidth(3), 3: FlexColumnWidth(1.3), 4: FlexColumnWidth(1.3), 5: FlexColumnWidth(2)},
                        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                        children: [
                          TableRow(decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: JetonsShell.slate200))), children: [
                            const SizedBox.shrink(),
                            cel(const Text('CODE', style: tete)),
                            cel(const Text('PRESTATION', style: tete)),
                            cel(const Text('NON ASSURÉ', style: tete, textAlign: TextAlign.right)),
                            cel(const Text('ASSURÉ', style: tete, textAlign: TextAlign.right)),
                            cel(const Text('SECTEUR', style: tete)),
                          ]),
                          for (final p in prov)
                            TableRow(decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: JetonsShell.slate100))), children: [
                              Checkbox(
                                  key: Key('cft:lot:case:${p.code}'),
                                  value: choix.contains(p.code),
                                  activeColor: JetonsShell.navy900,
                                  onChanged: (v) => cochees.value = {...choix.where((x) => x != p.code), if (v == true) p.code}),
                              cel(Text(p.code, style: const TextStyle(fontSize: 14, height: 20 / 14))),
                              cel(Text(p.libelle, style: const TextStyle(fontSize: 14, height: 20 / 14))),
                              cel(Text(_argent(p.prixNonAssure), textAlign: TextAlign.right, style: const TextStyle(fontSize: 14, height: 20 / 14))),
                              cel(Text(p.etatAssure == 'montant' ? _argent(p.prixAssure) : (p.etatAssure == 'nc' ? 'non couvert' : 'à valider'),
                                  textAlign: TextAlign.right, style: const TextStyle(fontSize: 14, height: 20 / 14))),
                              cel(p.secteur.isEmpty
                                  ? const Text('à renseigner', style: TextStyle(fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic, color: JetonsShell.danger600))
                                  : Text(p.secteur, style: const TextStyle(fontSize: 14, height: 20 / 14))),
                            ]),
                        ],
                      ))),
                ])),
        const SizedBox(height: 12),
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            Builder(
                builder: (modale) => BoutonSigh(
                    key: const Key('cft:lot:valider'),
                    libelle: 'Valider les prix cochés',
                    icone: LucideIcons.shieldCheck,
                    onPressed: () {
                      final codes = [for (final p in prov) if (cochees.value.contains(p.code)) p.code];
                      if (codes.isEmpty) {
                        ToastsSigh.afficher(modale, 'Aucun prix n’est coché.', type: TypeToast.erreur, detail: 'Cocher au moins un prix provisoire.');
                        return;
                      }
                      final v = ctl.valider();
                      if (v == null) {
                        ToastsSigh.afficher(modale, 'Renseignez le motif.', type: TypeToast.erreur, detail: 'Le motif est obligatoire : il est écrit sur chacune des versions.');
                        return;
                      }
                      final secteurSaisi = '${v['secteur'] ?? ''}'.trim();
                      final sansSecteur = [for (final p in prov) if (codes.contains(p.code) && p.secteur.isEmpty) p.code];
                      if (sansSecteur.isNotEmpty && secteurSaisi.isEmpty) {
                        ToastsSigh.afficher(modale, 'Le secteur manque pour ${sansSecteur.length} ligne(s) cochée(s).',
                            type: TypeToast.erreur, detail: 'Choisir le secteur dans la fenêtre : il est obligatoire pour valider un prix (${sansSecteur.take(3).join(', ')}…).');
                        return;
                      }
                      final r = tarifs.validerProvisoiresEnLot(
                          codes: codes, motif: '${v['motif']}', jour: _jour(c), secteurSaisi: secteurSaisi, poserSecteur: (code, secteur) => _poserSecteur(c, code, secteur));
                      if (!r.ok) {
                        ToastsSigh.afficher(modale, r.refus!.motif, type: TypeToast.erreur, detail: r.refus!.geste);
                        return;
                      }
                      fermer();
                      _recapitulatifLot(ctx, c, r.valeur!, {for (final p in prov) p.code: p.libelle});
                    }))
          ]);
}

/// Le récapitulatif du lot : combien de prix validés, combien refusés, et POURQUOI (le code du refus, son motif et le geste qui corrige, ligne par ligne).
void _recapitulatifLot(BuildContext ctx, ContexteEcran c, LotProvisoires lot, Map<String, String> libelles) {
  final depose = tarifsDeLEcran(c).fileul;
  afficherModale<void>(ctx,
      titre: 'Valider les prix provisoires : récapitulatif',
      taille: TailleModale.lg,
      corps: Column(key: const Key('cft:lot:recap'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        NoteSigh(
            '${lot.valides.length} prix ${depose ? 'déposé(s) à la mère' : 'validé(s)'}, ${lot.refuses.length} refusé(s).',
            ton: lot.refuses.isEmpty ? TonSigh.succes : TonSigh.attention,
            icone: lot.refuses.isEmpty ? LucideIcons.circleCheck : LucideIcons.triangleAlert),
        if (lot.refuses.isNotEmpty) ...[
          const SizedBox(height: 12),
          ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: SingleChildScrollView(
                  child: MiniTableauSigh(colonnes: [
                ColonneMini('Code', (r) => '${r['code']}'),
                ColonneMini('Prestation', (r) => libelles['${r['code']}'] ?? ''),
                ColonneMini('Cause', (r) => '${r['refus']}'),
                ColonneMini('Motif', (r) => '${r['motif']}'),
                ColonneMini('Geste', (r) => '${r['geste']}'),
              ], lignes: lot.refuses))),
        ],
      ]),
      pied: (fermer) => [BoutonSigh(libelle: 'Fermer', onPressed: fermer)]);
}

/// OUVRE LA MODALE DE PRIX d'une prestation depuis un autre écran (types de pièces certifiantes) : celle d'un [code] existant (changement de prix, validation en un geste), ou la CRÉATION d'une
/// prestation pré-remplie par [creation] (`code`, `libelle`, `famille`, `secteur`) ; [apres] reçoit le code de la prestation créée ou modifiée quand le moteur a accepté. Même modale, même moteur,
/// mêmes refus nommés que « Tarifs et prix » : aucun prix ne s'écrit à côté.
///
/// CORRECTIF du 25/11/2026 (« Modifier le prix » ouvrait « Nouvelle prestation ») : un [code] se résout dans les QUATRE espaces de codes du référentiel (code et alias, acte, ligne de grille,
/// analyse) — un type de pièce porte un code de GRILLE (`MT-FAP`), pas le code de la prestation (`MT04`). Un code qui ne se résout pas est un REFUS NOMMÉ, jamais une création silencieuse ;
/// [apres] reçoit alors le code tel que l'appelant l'a donné (le rattachement ne change pas d'espace de codes). Une création demandée depuis un autre écran (un type encore sans prestation)
/// s'ouvre sous le titre « Fixer le prix » et le nom de ce qu'on tarifie : le titre « Nouvelle prestation » reste celui du bouton de « Tarifs et prix ».
void ouvrirPrixPrestation(BuildContext ctx, ContexteEcran c, {String? code, Map<String, Object?>? creation, void Function(String code)? apres, TarifsPoste? tarifs, String? titre}) {
  if (code != null) {
    final p = prestationDuCode(TarifsPoste.lire(c.magasin), code);
    if (p == null) {
      ToastsSigh.afficher(ctx, 'Prestation de prix introuvable : « $code ».',
          type: TypeToast.erreur,
          detail: 'PRESTATION_INTROUVABLE — Ce code n’est ni un code, ni un alias, ni un acte, ni une ligne de grille du référentiel de prix. Vérifier le rattachement à « Tarifs et prix ».');
      return;
    }
    _modaleProposition(ctx, c, {'code': '${p['code']}', 'libelle': p['libelle']}, apres: apres == null ? null : (_) => apres(code), poste: tarifs);
  } else {
    _modaleProposition(ctx, c, null,
        creationInitiale: creation,
        apres: apres,
        poste: tarifs,
        titre: titre ?? 'Fixer le prix',
        sousTitre: '${creation?['libelle'] ?? ''}'.isEmpty ? null : '${creation!['libelle']}');
  }
}

/// La prestation d'un code dans les quatre espaces du référentiel : code ou alias, acte, ligne de grille, analyse ; `null` sinon.
Map<String, Object?>? prestationDuCode(ReferentielTarifs h, String code) => h.parCode[code] ?? h.parActe[code] ?? h.parGrille[code] ?? h.parAnalyse[code];

// --- La fiche de la prestation : création complète, modification hors prix, archivage (Direction, 08/12/2026) -------------------------------------

/// Les champs de la fiche d'une prestation HORS identité (code, libellé, catégorie) et HORS prix : libellé de la grille, autres codes, couverture, groupe de taxe DGI, centre de coût.
/// « Remboursable (M9) » se lit de la couverture : il ne se saisit pas à part.
List<ChampDef> _champsFichePrestation(ContexteEcran c) {
  final groupes = groupesTaxeEnVigueur(c.magasin, c.aujourdhui);
  final centres = c.magasin.collection('centresCouts').actives;
  return [
    const ChampDef(nom: 'libelleGrille', libelle: 'Libellé de la grille', col: ColChamp.demi, aide: 'Vide : identique au libellé de facturation.'),
    const ChampDef(nom: 'codesAlias', libelle: 'Autres codes', col: ColChamp.demi, indicatif: 'Séparés par des virgules', aide: 'Les codes d’avant ou de la grille imprimée qui désignent la même prestation.'),
    const ChampDef(nom: 'couverture', libelle: 'Couverture (remboursable M9)', type: TypeChamp.select, requis: true, col: ColChamp.demi, options: [
      OptionChamp('toutes', 'Toutes compagnies'),
      OptionChamp('sos', 'SOS seule'),
      OptionChamp('non', 'Non couvert'),
    ]),
    groupes.isEmpty
        ? const ChampDef(nom: 'groupeTaxe', libelle: 'Groupe de taxe DGI', col: ColChamp.demi, aide: 'Aucun référentiel de la DGI n’est chargé : le groupe se saisit tel que la DGI le nomme, ou se laisse vide.')
        : ChampDef(nom: 'groupeTaxe', libelle: 'Groupe de taxe DGI', type: TypeChamp.select, col: ColChamp.demi, options: [
            const OptionChamp('', '— Non réglé (à régler par le comptable) —'),
            for (final g in groupes) OptionChamp(g.code, g.libelle.isEmpty ? g.code : '${g.code} — ${g.libelle}'),
          ]),
    ChampDef(nom: 'centreCout', libelle: 'Centre de coût', type: TypeChamp.select, col: ColChamp.demi, options: [
      const OptionChamp('', '— Non rattaché —'),
      for (final x in centres) OptionChamp('${x['code']}', '${x['code']} — ${x['libelle']}'),
    ]),
  ];
}

/// Les valeurs de la fiche saisies par [_champsFichePrestation], telles qu'elles s'écrivent sur la fiche (`codesAlias` en liste, vides retirés).
Map<String, Object?> _valeursFichePrestation(Map<String, Object?> v) => {
      'libelleGrille': '${v['libelleGrille'] ?? ''}'.trim(),
      'codesAlias': [for (final a in '${v['codesAlias'] ?? ''}'.split(',')) if (a.trim().isNotEmpty) a.trim()],
      'groupeTaxe': '${v['groupeTaxe'] ?? ''}'.trim(),
      'centreCout': '${v['centreCout'] ?? ''}'.trim(),
    };

/// La couverture saisie → le champ `assurable` de la fiche (absent : toutes compagnies ; `sos` : SOS seule ; `false` : non couvert).
Object? _assurableDeCouverture(Object? couverture) => switch ('$couverture') { 'sos' => 'sos', 'non' => false, _ => null };
String _couvertureDeAssurable(Object? assurable) => assurable == 'sos' ? 'sos' : (assurable == false ? 'non' : 'toutes');

/// Le code du refus d'archiver une prestation encore utilisée.
const String codePrestationReferencee = 'PRESTATION_REFERENCEE';

/// LA GARDE DE L'ARCHIVAGE d'une prestation (Direction, 08/12/2026), la règle la plus sûre : REFUS NOMMÉ (jamais un simple avertissement) tant que la prestation est encore
/// référencée — par une convention ACTIVE (garantie de même libellé, exclusion ou accord préalable d'un souscripteur actif : les conventions s'appuient sur le libellé de
/// facturation), par une fiche ACTIVE du catalogue qui se facture à ce code (acte, analyse, examen d'imagerie, spécialité), ou par une proposition de prix en attente. Une
/// prestation archivée n'est plus proposée à la facturation (le référentiel ne lit que les fiches actives) ; les pièces émises gardent leur prix (RG-14 : rien n'est effacé).
RefusArchivage? refusArchivagePrestation(ContexteEcran c, Map<String, Object?> f) {
  final m = c.magasin;
  final code = '${f['code'] ?? ''}';
  String n(Object? x) => normaliser('${x ?? ''}').trim();
  final libelle = n(f['libelle']);
  final raisons = <String>[];
  if (libelle.isNotEmpty) {
    final garanties = m.collection('garanties').actives.where((g) => n(g['libelle']) == libelle).length;
    if (garanties > 0) raisons.add('$garanties garantie(s) de convention');
    for (final s in m.collection('souscripteurs').actives) {
      for (final k in const ['actesExclus', 'produitsExclus', 'accordPrealable']) {
        if ((s[k] as List? ?? const []).any((x) => n(x) == libelle)) {
          raisons.add('la convention de ${s['nom'] ?? s['id']}');
          break;
        }
      }
    }
  }
  final catalogue = [
    for (final a in m.collection('actes').actives) if (f['codeActe'] != null && a['code'] == f['codeActe']) 'l’acte ${a['code']}',
    for (final a in m.collection('analyses').actives) if (f['codeAnalyse'] != null && a['code'] == f['codeAnalyse']) 'l’analyse ${a['code']}',
    for (final e in m.collection('examensImagerie').actives) if ('${e['tarifCode'] ?? ''}' == code) 'l’examen d’imagerie ${e['code'] ?? e['libelle']}',
    for (final s in m.collection('specialites').actives) if ('${s['codePrixConsultation'] ?? ''}' == code) 'la spécialité ${s['libelle'] ?? s['code']}',
  ];
  raisons.addAll(catalogue);
  if (TarifsPoste.lire(m).versionsDe(code).any((v) => v['statut'] == 'propose')) raisons.add('une proposition de prix en attente');
  if (raisons.isEmpty) return null;
  return RefusArchivage(
      code: codePrestationReferencee,
      motif: '« $code » est encore référencée : ${raisons.join(', ')}. L’archiver la retirerait de la facturation sous ces références.',
      geste: 'Retirer d’abord la prestation de ces conventions et archiver la fiche du catalogue, ou décider la proposition en attente ; puis archiver la prestation.');
}

/// ARCHIVER une prestation (RG-14 : jamais supprimer ; annulable, restaurable depuis la Corbeille ; motif obligatoire). Refus nommé tant qu'elle est référencée.
Future<void> _archiverPrestation(BuildContext ctx, ContexteEcran c, Map<String, Object?> r) async {
  final col = c.magasin.collection(tarCollectionTarifs);
  final fiche = col.parId(r['id']);
  if (fiche == null) return;
  final refus = refusArchivagePrestation(c, fiche);
  if (refus != null) {
    ToastsSigh.afficher(ctx, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 12));
    return;
  }
  final motif = await confirmerAvecMotif(ctx,
      titre: 'Archiver la prestation « ${r['code']} » ?',
      message: 'Elle n’est plus proposée à la facturation ; les pièces déjà émises gardent leur prix. L’archivage est annulable et se restaure depuis la Corbeille.',
      libelleOk: 'Archiver',
      dangereux: true);
  if (motif == null || !ctx.mounted) return;
  try {
    final annuler = effetArchivageAvecMotif(col)(fiche, motif);
    ToastsSigh.afficher(ctx, 'Prestation « ${r['code']} » archivée.', type: TypeToast.succes, annuler: annuler, messageAnnulation: 'Archivage annulé.');
  } on EcritureRefusee catch (e) {
    ToastsSigh.afficher(ctx, e.motif, type: TypeToast.erreur);
  }
}

/// MODIFIER une prestation HORS PRIX (Direction, 08/12/2026) : corriger le libellé de facturation, le libellé de la grille, les autres codes, le service, la couverture, le groupe de
/// taxe, le centre de coût. Le CODE et la CATÉGORIE ne changent pas (le code est relu par les pièces émises, la catégorie fixe le rattachement acte / analyse / grille) ; le PRIX
/// se change par sa voie versionnée (proposition, puis Oui ou Non). Un libellé de facturation changé exige un motif et reste tracé (les conventions s'y appuient).
void _modaleModifierPrestation(BuildContext ctx, ContexteEcran c, Map<String, Object?> r) {
  final col = c.magasin.collection(tarCollectionTarifs);
  final fiche = col.parId(r['id']);
  if (fiche == null) return;
  final defs = <ChampDef>[
    ChampDef(nom: 'code', libelle: 'Code', lectureSeule: true, col: ColChamp.demi, aide: 'Le code ne change pas : les pièces émises le relisent.'),
    ChampDef(nom: 'famille', libelle: 'Catégorie', lectureSeule: true, col: ColChamp.demi, aide: 'Elle fixe le rattachement (acte, analyse, grille) : archiver puis recréer pour en changer.'),
    const ChampDef(nom: 'libelle', libelle: 'Libellé de facturation', requis: true, col: ColChamp.plein, aide: 'Les conventions d’assurance s’y appuient pour leurs exclusions : un changement exige un motif et reste tracé.'),
    _champSecteur(c, fiche['secteur'], requis: false, libelle: 'Service'),
    ..._champsFichePrestation(c),
    const ChampDef(nom: 'motifLibelle', libelle: 'Motif du changement de libellé', col: ColChamp.plein, aide: 'Obligatoire si le libellé de facturation change.'),
  ];
  final ctl = ControleurFormulaire(defs, {
    'code': '${fiche['code'] ?? ''}',
    'famille': _libelleFamille(fiche['famille']),
    'libelle': '${fiche['libelle'] ?? ''}',
    if ('${fiche['secteur'] ?? ''}'.isNotEmpty) 'secteur': '${fiche['secteur']}',
    'libelleGrille': '${fiche['libelleGrille'] ?? ''}',
    'codesAlias': ((fiche['codesAlias'] as List?) ?? const []).join(', '),
    'couverture': _couvertureDeAssurable(fiche['assurable']),
    'groupeTaxe': mecefGroupeTaxeDePrestation(fiche) ?? '',
    'centreCout': '${fiche['centreCout'] ?? ''}',
  });
  afficherModale<void>(ctx,
      titre: 'Modifier la prestation',
      sousTitre: '${fiche['code']} : ${fiche['libelle']} — le prix se change par « Proposer un changement »',
      taille: TailleModale.lg,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            Builder(
                builder: (modale) => BoutonSigh(
                    key: const Key('cft:modifier:enregistrer'),
                    libelle: 'Enregistrer',
                    icone: LucideIcons.save,
                    onPressed: () {
                      final v = ctl.valider();
                      if (v == null) {
                        ToastsSigh.afficher(modale, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                        return;
                      }
                      final libelle = '${v['libelle'] ?? ''}'.trim();
                      final libelleChange = libelle != '${fiche['libelle'] ?? ''}'.trim();
                      final motif = '${v['motifLibelle'] ?? ''}'.trim();
                      if (libelleChange && motif.isEmpty) {
                        ToastsSigh.afficher(modale, 'MOTIF_REQUIS : le libellé de facturation change, le motif est obligatoire.',
                            type: TypeToast.erreur, detail: 'Les conventions d’assurance s’appuient sur ce libellé : dire pourquoi il change.');
                        return;
                      }
                      final e = _valeursFichePrestation(v);
                      final alias = (e['codesAlias'] as List).cast<String>();
                      final h = TarifsPoste.lire(c.magasin);
                      final pris = [for (final a in alias) if (a != fiche['code'] && h.parCode[a] != null && h.parCode[a]!['id'] != fiche['id']) a];
                      if (pris.isNotEmpty) {
                        ToastsSigh.afficher(modale, 'CODE_EXISTANT : l’autre code « ${pris.first} » est déjà porté par une autre prestation.', type: TypeToast.erreur, detail: 'Retirer cet autre code, ou en choisir un libre.');
                        return;
                      }
                      String? vide(Object? x) => '${x ?? ''}'.trim().isEmpty ? null : '$x'.trim();
                      final patch = <String, Object?>{
                        'libelle': libelle,
                        'libelleGrille': vide(e['libelleGrille']),
                        'codesAlias': alias,
                        'secteur': vide(v['secteur']),
                        // La couverture ne s'écrit que si elle change (une fiche « toutes compagnies » ne porte pas de champ `assurable`).
                        if (_couvertureDeAssurable(fiche['assurable']) != '${v['couverture']}') 'assurable': _assurableDeCouverture(v['couverture']),
                        'groupeTaxe': vide(e['groupeTaxe'])?.toUpperCase(),
                        'centreCout': vide(e['centreCout']),
                        if (libelleChange) ...{
                          'libellePrecedent': fiche['libelle'],
                          'libelleModifiePar': acteur(c).nom,
                          'libelleModifieLe': c.aujourdhui.toIso8601String(),
                          'motifChangementLibelle': motif,
                        },
                      };
                      final VoidCallback annuler;
                      try {
                        annuler = col.mettreAJour(fiche['id'], patch);
                      } on EcritureRefusee catch (x) {
                        ToastsSigh.afficher(modale, x.motif, type: TypeToast.erreur);
                        return;
                      }
                      if (libelleChange) {
                        c.magasin.journaliser('Changement du libellé de facturation', 'CFG', 'prestation', '${fiche['code']}', {'libelle': fiche['libelle']}, {'libelle': libelle, 'motif': motif});
                      }
                      fermer();
                      ToastsSigh.afficher(ctx, 'Prestation « ${fiche['code']} » modifiée.', type: TypeToast.succes, annuler: annuler);
                    })),
          ]);
}

void _modaleProposition(BuildContext ctx, ContexteEcran c, Map<String, Object?>? ligne,
    {Map<String, Object?>? creationInitiale, void Function(String code)? apres, TarifsPoste? poste, String? titre, String? sousTitre}) {
  final h = TarifsPoste.lire(c.magasin);
  final p = ligne == null ? null : h.parCode['${ligne['code']}'];
  final s = p == null ? null : h.instantane(p, _jour(c));
  final tarifs = poste ?? _tarifs(c);
  final peutPassee = tarifs.peutDaterPasse;
  final peutValider = tarifs.peutDecider;
  final defs = <ChampDef>[
    if (ligne == null) ...[
      const ChampDef(nom: 'code', libelle: 'Code', requis: true, col: ColChamp.demi),
      const ChampDef(nom: 'libelle', libelle: 'Libellé de facturation', requis: true, col: ColChamp.demi),
      ChampDef(nom: 'famille', libelle: 'Famille', type: TypeChamp.select, requis: true, col: ColChamp.demi, options: [
        for (final f in _famillesPrestations) OptionChamp(f.$1, f.$2),
        const OptionChamp('LABO', 'Analyses de laboratoire'),
        const OptionChamp('IMAGERIE', 'Imagerie médicale'),
      ]),
      // « VICE VERSA » (Direction, 24/11/2026) : une prestation de consultation créée ici se rattache à sa spécialité sans double saisie ; le lien vit sur la spécialité (`codePrixConsultation`).
      if (_specialitesSansTarif(c.magasin).isNotEmpty)
        ChampDef(
            nom: 'specialite',
            libelle: 'Spécialité rattachée',
            type: TypeChamp.select,
            col: ColChamp.demi,
            condition: (controle: 'famille', quand: ['CONSULTATION']),
            options: [const OptionChamp('', '— Aucune —'), for (final x in _specialitesSansTarif(c.magasin)) OptionChamp('${x['code']}', '${x['libelle'] ?? x['code']}')]),
      // LA FICHE COMPLÈTE (Direction, 08/12/2026) : tout ce que la fiche de la prestation porte se saisit dès la création.
      ..._champsFichePrestation(c),
    ],
    _champSecteur(c, p?['secteur']),
    const ChampDef(nom: 'prixNonAssure', libelle: 'Prix non assuré (FCFA)', type: TypeChamp.nombre, requis: true, col: ColChamp.demi),
    const ChampDef(nom: 'etatAssure', libelle: 'Colonne assurée', type: TypeChamp.select, requis: true, col: ColChamp.demi, options: [
      OptionChamp('montant', 'Un montant'),
      OptionChamp('nc', 'NON COUVERT par les assurances'),
      OptionChamp('manquant', 'Non renseignée (ligne non facturable à l’assuré)'),
      OptionChamp('unique', 'Prix unique (aucune colonne assurée)'),
    ]),
    const ChampDef(nom: 'prixAssure', libelle: 'Prix assuré (FCFA)', type: TypeChamp.nombre, col: ColChamp.demi),
    ChampDef(
        nom: 'dateEffet',
        libelle: 'Date d’effet',
        type: TypeChamp.date,
        requis: true,
        col: ColChamp.demi),
    if (peutPassee)
      const ChampDef(
          nom: 'datePassee',
          libelle: 'Date antérieure à aujourd’hui (refusée si une pièce porte déjà cette prestation depuis cette date)',
          type: TypeChamp.case_,
          col: ColChamp.plein),
    const ChampDef(nom: 'motif', libelle: 'Motif du changement', type: TypeChamp.textarea, requis: true, col: ColChamp.plein),
  ];
  final ctl = ControleurFormulaire(defs, {
    if (ligne == null) 'couverture': 'toutes',
    if (ligne == null && creationInitiale != null) for (final e in creationInitiale.entries) if (e.value != null && '${e.value}'.isNotEmpty) e.key: e.value,
    if ('${p?['secteur'] ?? ''}'.isNotEmpty) 'secteur': '${p!['secteur']}',
    'etatAssure': s?.etatAssure ?? '${creationInitiale?['etatAssure'] ?? 'montant'}',
    'dateEffet': _jour(c),
    if (s?.na != null) 'prixNonAssure': '${s!.na}',
    if (s != null && s.etatAssure == 'montant' && s.pa != null) 'prixAssure': '${s.pa}',
  });
  // L'INFO-BULLE (T6, Direction, 11/11/2026) : l'utilisateur qui modifie un prix apprend que la date passée est une autorité de la DAF et de la Direction ; les profils sont
  // lus du moteur, jamais écrits ici.
  final msgInfo = peutPassee
      ? 'Vous détenez l’autorité de la date d’effet antérieure : cochez la case et motivez. Elle est refusée si une pièce porte déjà cette prestation depuis cette date.'
      : 'Une date d’effet antérieure à aujourd’hui est une autorité de ${tarProfilsDatePassee(tarifs.profilsDatePassee)} : demandez-la à l’un de ces profils.';
  void envoyer(BuildContext modale, VoidCallback fermer, bool valider) {
    final v = ctl.valider();
    if (v == null) {
      ToastsSigh.afficher(modale, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
      return;
    }
    final d = DemandeProposition(
      code: ligne != null ? '${ligne['code']}' : '${v['code']}'.trim(),
      prixNonAssure: v['prixNonAssure'],
      etatAssure: '${v['etatAssure']}',
      prixAssure: v['prixAssure'],
      dateEffet: '${v['dateEffet']}',
      motif: '${v['motif'] ?? ''}',
      datePassee: v['datePassee'] == true,
      valider: valider,
      creation: ligne == null
          ? {
              'libelle': v['libelle'],
              'famille': v['famille'],
              'secteur': (v['secteur'] ?? '') == '' ? null : v['secteur'],
              'source': 'Saisi à l’écran « Tarifs et prix »',
              ..._valeursFichePrestation(v),
            }
          : null,
      assurable: ligne == null ? _assurableDeCouverture(v['couverture']) : null,
    );
    final r = tarifs.proposer(d);
    if (!r.ok) {
      ToastsSigh.afficher(modale, r.refus!.motif, type: TypeToast.erreur, detail: r.refus!.geste);
      return;
    }
    if (!r.depose) _poserSecteur(c, ligne != null ? '${ligne['code']}' : '${v['code']}'.trim(), '${v['secteur']}');
    if (!r.depose && ligne == null && v['famille'] == 'CONSULTATION') _rattacherSpecialite(c, '${v['code']}'.trim(), '${v['specialite'] ?? ''}');
    apres?.call(ligne != null ? '${ligne['code']}' : '${v['code']}'.trim());
    fermer();
    if (r.depose) {
      ToastsSigh.afficher(ctx, 'Demande déposée à la mère : elle l’applique après avoir refait les contrôles.',
          type: TypeToast.succes, detail: 'Ce poste ne peut pas écrire une version de prix (la mère seule écrit) ; le verdict revient ici.');
    } else if (r.valideeEnUnGeste) {
      ToastsSigh.afficher(ctx, 'Changement de prix validé : il prend effet le ${dateFR(DateTime.parse('${r.version!['dateEffet']}'))}.',
          type: TypeToast.succes, detail: 'Validé en un geste par votre rôle ; les pièces déjà émises gardent leur prix.');
    } else {
      ToastsSigh.afficher(ctx, 'Proposition enregistrée : elle attend la décision (Oui ou Non).',
          type: TypeToast.succes, detail: 'Le prix en vigueur ne change pas avant le Oui.');
      EcranTarifsEtPrix.versOnglet.value = 'alertes';
    }
  }

  afficherModale<void>(ctx,
      titre: ligne != null ? 'Proposer un changement de prix' : (titre ?? 'Nouvelle prestation'),
      sousTitre: ligne != null ? '${ligne['code']} : ${ligne['libelle']}' : sousTitre,
      // La création porte toute la fiche (Direction, 08/12/2026) : une modale plus large, deux champs par ligne.
      taille: ligne == null ? TailleModale.lg : TailleModale.md,
      corps: cfaPile([
        // 23/11/2026 : les deux notes « créée sans prix… » et « Deux états, visibles… » sont retirées (texte seul ; le circuit Enregistrer / Valider est inchangé).
        if (ligne != null)
          NoteSigh(
              'Prix en vigueur aujourd’hui : ${_argent(s?.na)} non assuré. Une proposition ne change rien tant que ${tarProfilsDatePassee(tarifs.profilsDecider)} n’a pas répondu Oui ; les pièces déjà émises gardent leur prix.'),
        // LIGNE SANS PRIX (16/11/2026, §7) : des pièces d'assurés attendent le prix assuré de cet acte ; il se lit à LEUR date, l'écran dit quelle date d'effet les débloque.
        if (ligne != null &&
            guidePiecesEnAttenteDePrix(piecesEnAttenteDePrix(c.magasin.collection('factures').actives, acteCode: p?['codeActe'] ?? ligne['code']), _jour(c)) != null)
          NoteSigh(guidePiecesEnAttenteDePrix(piecesEnAttenteDePrix(c.magasin.collection('factures').actives, acteCode: p?['codeActe'] ?? ligne['code']), _jour(c))!,
              key: const Key('tarifs:pieces-en-attente'), ton: TonSigh.attention, icone: LucideIcons.calendarClock),
        Tooltip(message: msgInfo, child: FormulaireSigh(controleur: ctl)),
        Row(children: [
          const Icon(LucideIcons.info, size: 14, color: JetonsShell.slate400),
          const SizedBox(width: 6),
          Expanded(child: Text(msgInfo, key: const Key('tarifs:info-date-passee'), style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500))),
        ]),
      ], espace: 12),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            Builder(builder: (modale) => BoutonSigh(libelle: 'Enregistrer', icone: LucideIcons.send, variante: VarianteBouton.secondaire, onPressed: () => envoyer(modale, fermer, false))),
            // La commande « Valider » est ABSENTE hors de la liste de rôles de la famille ; le moteur refuse de toute façon (VALIDATION_RESERVEE).
            if (peutValider) Builder(builder: (modale) => BoutonSigh(libelle: 'Valider', icone: LucideIcons.shieldCheck, onPressed: () => envoyer(modale, fermer, true))),
          ]);
}

Future<void> _decider(BuildContext ctx, ContexteEcran c, Map<String, Object?> v, String decision) async {
  final tarifs = _tarifs(c);
  void issue(IssueTarif r, String ok) {
    if (!r.ok) {
      ToastsSigh.afficher(ctx, r.refus!.motif, type: TypeToast.erreur, detail: r.refus!.geste);
      return;
    }
    ToastsSigh.afficher(
        ctx,
        r.proposition
            ? 'Votre Oui est enregistré comme PROPOSITION : la décision revient à la Direction sur la mère.'
            : (r.depose ? 'Demande de décision déposée à la mère : elle l’applique et le verdict revient ici.' : ok),
        type: TypeToast.succes);
    EcranTarifsEtPrix.versOnglet.value = 'alertes';
  }

  if (decision == 'oui') {
    final date = ControleurFormulaire([const ChampDef(nom: 'date', libelle: 'Date d’effet', type: TypeChamp.date, requis: true, col: ColChamp.plein)], {'date': _jour(c)});
    final msg = 'Le prix ${v['code']} passera à ${_argent(v['prixNonAssure'])} non assuré'
        '${v['etatAssure'] == 'montant' ? ' et ${money(v['prixAssure'], avecDevise: false)} assuré' : ''}'
        '${v['dateEffet'] != null ? ', à partir du ${dateFR(DateTime.parse('${v['dateEffet']}'))}' : ', à la date que vous fixez ci-dessous'}. Les pièces déjà émises gardent leur prix.';
    await afficherModale<void>(ctx,
        titre: 'Valider ce changement de prix ?',
        taille: TailleModale.sm,
        corps: cfaPile([NoteSigh(msg), if (v['dateEffet'] == null) FormulaireSigh(controleur: date)], espace: 12),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              // Décision AD du 23/11/2026 : sur un poste rattaché, ce Oui est une PROPOSITION ; le détenteur du geste réservé peut en plus VALIDER À DISTANCE par une décision signée (commande ABSENTE sinon).
              if (tarifs.fileul && tarifs.gestes.peut(tarifs.role, gesteValiderADistance))
                Builder(
                    builder: (modale) => BoutonSigh(
                        key: const Key('tarifs:valider-distance'),
                        libelle: 'Valider à distance (signé)',
                        icone: LucideIcons.shieldCheck,
                        variante: VarianteBouton.secondaire,
                        onPressed: () async {
                          final motifSigne = await confirmerAvecMotif(modale,
                              titre: 'Valider à distance ?',
                              message: 'Votre décision est SIGNÉE (votre nom, votre rôle, la date, votre motif, une empreinte) et déposée à la mère, qui l’applique sous votre rôle après avoir contrôlé votre droit.',
                              libelleOk: 'Signer et déposer');
                          if (motifSigne == null) return;
                          final r = tarifs.validerADistance('${v['id']}', decision: 'oui', motif: motifSigne, dateEffet: v['dateEffet'] == null ? '${date['date']}' : null);
                          if (!r.ok) {
                            if (modale.mounted) ToastsSigh.afficher(modale, r.refus!.motif, type: TypeToast.erreur, detail: r.refus!.geste);
                            return;
                          }
                          fermer();
                          issue(r, 'Décision signée déposée à la mère.');
                        })),
              BoutonSigh(
                  libelle: 'Oui, valider',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final r = tarifs.decider('${v['id']}', 'oui', dateEffet: v['dateEffet'] == null ? '${date['date']}' : null);
                    if (!r.ok) {
                      ToastsSigh.afficher(ctx, r.refus!.motif, type: TypeToast.erreur, detail: r.refus!.geste);
                      return;
                    }
                    fermer();
                    issue(r, 'Changement de prix validé.');
                  }),
            ]);
    return;
  }
  final motif = await confirmerAvecMotif(ctx,
      titre: 'Refuser ce changement de prix ?',
      message: 'Le prix de ${v['code']} ne change pas. Le refus reste lisible à l’historique avec son motif.',
      libelleOk: 'Non, refuser',
      dangereux: true);
  if (motif == null) return;
  if (!ctx.mounted) return;
  issue(tarifs.decider('${v['id']}', 'non', motif: motif), 'Changement de prix refusé.');
}

/// « Oui à tout », ENCADRÉ : jamais sans la comparaison ligne à ligne sous les yeux. Chaque ligne passe par la décision ordinaire ; celles qui ne passent pas sont nommées.
Future<void> _ouiATout(BuildContext ctx, ContexteEcran c, List<Map<String, Object?>> versions) async {
  final tarifs = _tarifs(c);
  final lignes = _comparaison(c, versions);
  final seuil = tarifs.seuilVariation();
  final aDater = versions.any((v) => v['dateEffet'] == null);
  final date = ControleurFormulaire([const ChampDef(nom: 'date', libelle: 'Date d’effet des propositions à dater', type: TypeChamp.date, requis: true, col: ColChamp.plein)], {'date': _jour(c)});
  await afficherModale<void>(ctx,
      titre: 'Oui à tout : comparaison ligne à ligne',
      taille: TailleModale.xl,
      corps: Column(key: const Key('tarifs:comparaison-oui-a-tout'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        NoteSigh(
            '${lignes.length} changement(s) de prix vont être acceptés après lecture de cette comparaison. Chaque ligne passe par le contrôle d’usage : celles qu’une pièce déjà émise empêche sont refusées en nommant la pièce, les autres prennent effet. Les pièces déjà émises gardent leur prix.'
            '${seuil != null ? ' Une variation au-delà de $seuil % n’est jamais acceptée en bloc : elle se décide seule.' : ''}',
            ton: TonSigh.attention,
            icone: LucideIcons.triangleAlert),
        if (aDater) ...[const SizedBox(height: 12), FormulaireSigh(controleur: date)],
        const SizedBox(height: 12),
        ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 384),
            child: SingleChildScrollView(
                child: MiniTableauSigh(colonnes: [
              ColonneMini('Code', (r) => '${r['code']}'),
              ColonneMini('Prestation', (r) => '${r['libelle']}'),
              ColonneMini('Non assuré en vigueur', (r) => _argent(r['actuelNA']), droite: true),
              ColonneMini('Non assuré proposé', (r) => _argent(r['propose']), droite: true),
              ColonneMini('Variation', (r) => _texteVariation(r['pct']), droite: true),
              ColonneMini('Assuré en vigueur', (r) => '${r['actuelA']}'),
              ColonneMini('Assuré proposé', (r) => '${r['proposeA']}'),
              ColonneMini('Date d’effet', (r) => (r['v'] as Map)['dateEffet'] != null ? dateFR(DateTime.parse('${(r['v'] as Map)['dateEffet']}')) : 'à fixer'),
              ColonneMini('Pièces (30 jours)', (r) => nombre(r['pieces']), droite: true),
            ], lignes: lignes))),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Oui à tout (${lignes.length})',
                icone: LucideIcons.checkCheck,
                onPressed: () {
                  final r = tarifs.deciderTous(comparaisonAffichee: true, ids: [for (final v in versions) '${v['id']}'], dateEffet: aDater ? '${date['date']}' : null);
                  if (!r.ok) {
                    ToastsSigh.afficher(ctx, r.refus!.motif, type: TypeToast.erreur, detail: r.refus!.geste);
                    return;
                  }
                  fermer();
                  final b = r.rapport!;
                  ToastsSigh.afficher(ctx,
                      '${b.acceptees.length} changement(s) accepté(s)${b.refusees.isNotEmpty ? ', ${b.refusees.length} refusé(s) par le moteur' : ''}${b.exclues.isNotEmpty ? ', ${b.exclues.length} à décider seul(s)' : ''}.',
                      type: b.refusees.isNotEmpty || b.exclues.isNotEmpty ? TypeToast.attention : TypeToast.succes,
                      detail: b.refusees.take(3).map((x) => '${x['code']} : ${x['refus']}').join(' ; '));
                  EcranTarifsEtPrix.versOnglet.value = 'alertes';
                }),
          ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Ce que « Catalogue tarifaire » (`cfg_catalogue.dart`) lit d'ici : la VUE DE RÉFÉRENCE ne saisit aucun prix, elle lit les mêmes lignes que « Tarifs et prix »
// et renvoie ici pour modifier un prix.
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les lignes du moteur des prix au jour de l'écran (une par prestation non archivée : prix en vigueur, version, état, couverture).
List<Map<String, Object?>> lignesPrixDuJour(ContexteEcran c, bool Function(Map<String, Object?>) filtre) => _lignes(c, filtre);

/// Les états possibles d'un prix (filtre « État du prix »).
List<String> get etatsPrixPossibles => _etatsPrix;

/// Le libellé d'une famille de tarif (réglage `libelles.cfg.famillesTarif`).
String libellePrixFamille(Object? f) => _libelleFamille(f);

BadgeSigh badgeEtatPrix(Map<String, Object?> r) => _badgeEtat(r);

String texteAssurePrix(Map<String, Object?> r) => _texteAssure(r);

Widget celluleAssurePrix(Map<String, Object?> r) => _celluleAssure(r);

/// Le profil courant détient-il le geste de décider un prix ?
bool peutDeciderUnPrix(ContexteEcran c) => _tarifs(c).peutDecider;

/// Le rattachement d'une prestation à un CENTRE DE COÛT (Configuration v2, 07/12/2026) : un champ de la fiche tarifée (`centreCout`), vide par défaut ; il sert aussi à
/// « Centres de coûts » (prestations liées). Sur un poste qui ne tient pas la configuration, le refus de la mère se dit.
void _modaleCentreCout(BuildContext ctx, ContexteEcran c, Map<String, Object?> r) {
  final fiche = TarifsPoste.lire(c.magasin).parCode['${r['code']}'];
  if (fiche == null) return;
  final centres = c.magasin.collection('centresCouts').actives;
  final ctl = ControleurFormulaire([
    ChampDef(
        nom: 'centreCout',
        libelle: 'Centre de coût',
        type: TypeChamp.select,
        col: ColChamp.plein,
        aide: centres.isEmpty ? 'Aucun centre de coût n’est défini : les créer à « Centres de coûts ».' : null,
        options: [const OptionChamp('', '— Non rattaché —'), for (final x in centres) OptionChamp('${x['code']}', '${x['code']} — ${x['libelle']}')]),
  ], {'centreCout': '${fiche['centreCout'] ?? ''}'});
  afficherModale<void>(ctx,
      titre: 'Centre de coût — ${r['libelle']}',
      taille: TailleModale.sm,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('cft:centre:enregistrer'),
                libelle: 'Enregistrer',
                icone: LucideIcons.check,
                onPressed: () {
                  final v = '${ctl['centreCout'] ?? ''}';
                  try {
                    c.magasin.collection(tarCollectionTarifs).mettreAJour(fiche['id'], {'centreCout': v.isEmpty ? null : v});
                  } on EcritureRefusee catch (e) {
                    ToastsSigh.afficher(ctx, e.motif, type: TypeToast.erreur);
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, v.isEmpty ? 'Prestation détachée de son centre de coût.' : 'Prestation rattachée au centre $v.', type: TypeToast.succes);
                }),
          ]);
}

/// LA RÉVISION PAR LOT (Configuration v2, 07/12/2026) : pourcentage ou montant, sur les prestations de l'onglet (filtrées par catégorie et service), APERÇU avant / après,
/// puis une PROPOSITION de nouvelle version datée par ligne retenue (circuit ordinaire : Oui ou Non ; les pièces émises gardent leur prix). Les médicaments n'y sont jamais (RG-02).
void _modaleRevisionLot(BuildContext ctx, ContexteEcran c, List<Map<String, Object?>> lignes) {
  final familles = {for (final l in lignes) '${l['familleFiltre']}'}.toList()..sort();
  final secteurs = {for (final l in lignes) '${l['secteurFiltre']}'}.toList()..sort();
  final ctl = ControleurFormulaire([
    ChampDef(nom: 'famille', libelle: 'Catégorie', type: TypeChamp.select, col: ColChamp.demi, options: [const OptionChamp('', 'Toutes'), for (final f in familles) OptionChamp(f)]),
    ChampDef(nom: 'secteur', libelle: 'Service', type: TypeChamp.select, col: ColChamp.demi, options: [const OptionChamp('', 'Tous'), for (final s in secteurs) OptionChamp(s)]),
    const ChampDef(
        nom: 'mode',
        libelle: 'Révision',
        type: TypeChamp.select,
        requis: true,
        col: ColChamp.demi,
        options: [OptionChamp(tarRevisionPourcentage, 'En pourcentage'), OptionChamp(tarRevisionMontant, 'En montant (FCFA)')]),
    const ChampDef(nom: 'valeur', libelle: 'Hausse (+) ou baisse (−)', type: TypeChamp.nombre, requis: true, col: ColChamp.demi, aide: 'Exemple : 5 pour +5 %, −500 pour une baisse de 500 F.'),
    const ChampDef(nom: 'dateEffet', libelle: 'Date d’effet de la nouvelle version', type: TypeChamp.date, requis: true, col: ColChamp.demi),
    const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, requis: true, col: ColChamp.plein),
  ], {'mode': tarRevisionPourcentage, 'dateEffet': _jour(c)});
  List<LigneRevisionPrix> apercu() {
    final f = '${ctl['famille'] ?? ''}', s = '${ctl['secteur'] ?? ''}';
    final valeur = num.tryParse('${ctl['valeur'] ?? ''}'.replaceAll(',', '.').replaceAll('−', '-').trim()) ?? 0;
    return tarApercuRevision([
      for (final l in lignes)
        if ((f.isEmpty || l['familleFiltre'] == f) && (s.isEmpty || l['secteurFiltre'] == s))
          (code: '${l['code']}', libelle: '${l['libelle']}', na: l['na'] as num?, pa: l['pa'] as num?, etatAssure: l['etatAssure'] as String?)
    ], mode: '${ctl['mode']}', valeur: valeur);
  }

  afficherModale<void>(ctx,
      titre: 'Réviser les prix par lot',
      sousTitre: 'Une proposition de nouvelle version datée par prestation retenue',
      taille: TailleModale.lg,
      corps: ListenableBuilder(
          listenable: ctl,
          builder: (bctx, _) {
            final a = apercu();
            final retenues = a.where((x) => x.retenue).length;
            return cfaPile([
              const NoteSigh(
                  'Aucun prix passé n’est réécrit : chaque ligne retenue devient une proposition datée, décidée ensuite par Oui ou Non (onglet « Alertes »). Les pièces déjà émises gardent leur prix. Les médicaments ne sont jamais révisés ici (prix d’achat, aucune marge).',
                  icone: LucideIcons.info),
              FormulaireSigh(controleur: ctl),
              Text('Aperçu : $retenues prestation(s) retenue(s) sur ${a.length}.',
                  key: const Key('cft:revision-compte'), style: const TextStyle(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: JetonsShell.slate700)),
              MiniTableauSigh(colonnes: [
                ColonneMini('Code', (x) => '${x['code']}'),
                ColonneMini('Prestation', (x) => '${x['libelle']}'),
                ColonneMini('Avant', (x) => '${x['avant']}', droite: true),
                ColonneMini('Après', (x) => '${x['apres']}', droite: true),
                ColonneMini('Assuré avant → après', (x) => '${x['assure']}'),
                ColonneMini('Retenue', (x) => '${x['etat']}'),
              ], lignes: [
                for (final x in a.take(60))
                  {
                    'code': x.code,
                    'libelle': x.libelle,
                    'avant': _argent(x.avantNa),
                    'apres': x.apresNa == null ? '—' : _argent(x.apresNa),
                    'assure': x.etatAssure == 'montant' ? '${_argent(x.avantPa)} → ${_argent(x.apresPa)}' : 'inchangé',
                    'etat': x.retenue ? 'Oui' : tarMotifsRevision[x.refus] ?? x.refus,
                  }
              ], vide: 'Aucune prestation dans cette sélection.'),
            ], espace: 12);
          }),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('cft:revision-appliquer'),
                libelle: 'Proposer les nouvelles versions',
                icone: LucideIcons.send,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) {
                    ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  final valeur = num.tryParse('${v['valeur'] ?? ''}'.replaceAll(',', '.').replaceAll('−', '-').trim());
                  final refus = tarRefusRevision(mode: '${v['mode']}', valeur: valeur, dateEffet: '${v['dateEffet'] ?? ''}', aujourdhui: _jour(c));
                  if (refus != null) {
                    ToastsSigh.afficher(ctx, refus, type: TypeToast.erreur);
                    return;
                  }
                  final tarifs = _tarifs(c);
                  var deposees = 0;
                  final echecs = <String>[];
                  for (final x in apercu().where((x) => x.retenue)) {
                    final r = tarifs.proposer(DemandeProposition(
                      code: x.code,
                      prixNonAssure: x.apresNa,
                      etatAssure: x.etatAssure ?? 'montant',
                      prixAssure: x.etatAssure == 'montant' ? x.apresPa : null,
                      dateEffet: '${v['dateEffet']}',
                      motif: 'Révision par lot : ${v['motif']}',
                      datePassee: false,
                      valider: false,
                    ));
                    if (r.ok) {
                      deposees++;
                    } else {
                      echecs.add('${x.code} : ${r.refus!.motif}');
                    }
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, '$deposees proposition(s) de prix déposée(s)${echecs.isEmpty ? '' : ', ${echecs.length} refusée(s)'}.',
                      type: echecs.isEmpty ? TypeToast.succes : TypeToast.attention,
                      detail: echecs.isEmpty ? 'Elles attendent la décision (Oui ou Non) ; le prix en vigueur ne change pas avant.' : echecs.take(6).join('\n'),
                      duree: const Duration(seconds: 10));
                  if (deposees > 0) EcranTarifsEtPrix.versOnglet.value = 'alertes';
                }),
          ]);
}
