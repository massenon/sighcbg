import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/donnees_navigation.dart';
import '../core/icones.dart';
import '../core/jetons_shell.dart';
import '../donnees/magasin.dart';
import '../donnees/tarifs_poste.dart';
import '../kit/champ_sensible.dart' show AccesSensible;
import '../kit/cible_fiche.dart';
import '../kit/modale.dart';
import 'entrees_recherche.dart';

/// Un résultat de la recherche globale : où il mène (écran, et onglet si c'est une rubrique).
class ResultatRecherche {
  const ResultatRecherche({required this.label, required this.detail, required this.icone, required this.ecran, this.onglet, this.type, this.cible});
  final String label, detail, icone, ecran;
  final String? onglet;

  /// Pour une FICHE (Direction, 23/11/2026) : son type (la pastille) et la cible à ouvrir PAR IDENTIFIANT ; `ecran` est alors l'écran de la fiche.
  final TypeFiche? type;
  final CibleFiche? cible;
}

class GroupeRecherche {
  const GroupeRecherche(this.groupe, this.resultats);
  final String groupe;
  final List<ResultatRecherche> resultats;
}

/// Un écran est-il ouvert à ce rôle ? Une page d'accueil de module (hub) l'est quand le MODULE est ouvert au rôle ET qu'il en voit un écran : un écran accordé seul
/// par une surcharge (l'aide-soignante et les constantes) n'ouvre pas la page du module.
bool ecranOuvertAuRole(DonneesNavigation nav, String role, String id) {
  final e = nav.manifeste.ecran(id);
  if (e == null) return false;
  if (!e.hub) return nav.matrice.peutVoir(role, id);
  if (!nav.moduleVisible(role, e.module)) return false;
  return nav.manifeste.tousLesEcrans.any((x) => !x.hub && x.module == e.module && nav.matrice.peutVoir(role, x.id));
}

/// La correspondance de la recherche globale : sans casse ni accents (comme le tableau), et au PLURIEL près : chaque mot de la requête, privé de son « s » ou « x » final (« fournisseurs » →
/// « fournisseur »), doit figurer dans le texte (« Fournisseur » comme « Fournisseurs »). Une requête de plusieurs mots les veut tous, dans n'importe quel ordre.
bool correspondRecherche(Object? botte, String requete) => RechercheFiches.correspondTolerant(botte, requete);

String _tarifCourt(Fiche a) {
  final prix = a['prix'];
  if (prix == null) return 'tarif à valider';
  final base = money(prix, avecDevise: false);
  if (a['tarifProvisoire'] == true) return '$base (valeur d’attente)';
  if (a['nonCouvert'] == true) return '$base · assuré : non couvert';
  final pa = a['prixAssure'];
  if (pa != null && pa != prix) return '$base · assuré ${money(pa, avecDevise: false)}';
  return base;
}

/// `SIGH.app.rechercher(q, role)` de la maquette : les groupes de résultats de la recherche globale pour un rôle. UNE logique, deux habillages (le modal
/// et les vecteurs). Un résultat ne mène JAMAIS où le profil n'a pas accès (RG-13) : écrans, rubriques, et chaque famille de fiches passent par les droits.
List<GroupeRecherche> rechercheGlobale({
  required String requete,
  required String role,
  required DonneesNavigation nav,
  required Magasin magasin,
  DateTime? aujourdhui,
  bool fiches = false,
}) {
  final auj = aujourdhui ?? DateTime.now();
  final q = requete.trim();
  if (q.length < 2) return const [];
  bool autorise(String id) => ecranOuvertAuRole(nav, role, id);
  bool ok(String texte) => correspond(texte, q);
  // Les écrans et les familles ajoutées (fournisseurs, prescripteurs) cherchent au pluriel près ; les autres familles gardent la correspondance de la maquette (vecteurs de parité).
  bool okTolerant(String texte) => correspondRecherche(texte, q);
  String t(Object? x) => x == null ? '' : '$x';
  final groupes = <GroupeRecherche>[];
  final avecFiches = fiches;
  final acces = AccesSensible.depuis(role: role, magasin: magasin, donnees: nav.matrice);

  // LES FICHES (Direction, 23/11/2026) : les neuf types, classés, groupés par type, chacun menant à SA fiche par identifiant ; le filtre « Patients : … » limite au type. Les groupes de fiches
  // passent avant les écrans. Sans `fiches`, les anciennes familles (liste du répertoire) subsistent : c'est la forme des vecteurs de parité de la maquette.
  if (fiches) {
    final entrees = entreesDeRecherche(magasin, acces: acces, aujourdhui: auj);
    for (final g in RechercheFiches.chercher(entrees, q, autorise: autorise, max: 5)) {
      groupes.add(GroupeRecherche(g.type.pluriel, [
        for (final r in g.resultats)
          ResultatRecherche(
              label: r.entree.libelle,
              detail: r.entree.sousTitre,
              icone: r.entree.icone,
              ecran: r.entree.ecran,
              type: g.type,
              cible: CibleFiche(g.type, r.entree.id, ecran: r.entree.ecran))
      ]));
    }
    // Le filtre de type ne cherche QUE ces fiches : ni écrans, ni rubriques, ni autres familles.
    if (RechercheFiches.analyser(q).filtre != null) return groupes;
  }

  // LES ÉCRANS : tous ceux du manifeste que le rôle voit sont indexés par leur libellé, leur titre et leur module (jamais une liste à part). Le libellé ou le titre qui correspond passe AVANT
  // une correspondance par le seul nom du module (« fournisseur » : l'écran « Fournisseurs » avant les six écrans du module « Achats & Fournisseurs » qui ne l'ont que pour module) ;
  // la liste n'est plus tronquée à six, elle l'est à douze, après ce classement.
  final parLibelle = <EcranNav>[];
  final parModule = <EcranNav>[];
  for (final e in nav.manifeste.tousLesEcrans) {
    if (e.standalone || !autorise(e.id)) continue;
    if (okTolerant('${e.label} ${nav.titreDeclare(e.id) ?? ''}')) {
      parLibelle.add(e);
    } else if (okTolerant('${e.moduleLabel} ${nav.descriptionDeclaree(e.id) ?? ''}')) {
      parModule.add(e);
    }
  }
  final ecrans = [...parLibelle, ...parModule].take(12).toList();
  if (ecrans.isNotEmpty) {
    groupes.add(GroupeRecherche('Écrans', [
      for (final e in ecrans) ResultatRecherche(label: e.label, detail: e.moduleLabel, icone: e.icone ?? 'circle', ecran: e.id)
    ]));
  }

  // Rubriques : la recherche ouvre la page ET l'onglet concerné.
  final rubriques = [
    for (final r in nav.barre.rubriques)
      if (ok('${r.label} ${r.motsCles}') && autorise(r.ecran)) r
  ].take(6).toList();
  if (rubriques.isNotEmpty) {
    groupes.add(GroupeRecherche('Rubriques', [
      for (final r in rubriques)
        () {
          final e = nav.manifeste.ecran(r.ecran);
          return ResultatRecherche(label: r.label, detail: '${e?.label ?? r.ecran}, onglet', icone: e?.icone ?? 'panel-top', ecran: r.ecran, onglet: r.onglet);
        }()
    ]));
  }

  void famille(String titre, List<Fiche> fiches, bool Function(Fiche) filtre, int max, ResultatRecherche Function(Fiche) vers,
      {String? droit}) {
    // Avec les fiches, les six familles qu'elles remplacent (liste du répertoire) ne s'affichent plus : le résultat ouvre la FICHE, pas la liste.
    if (avecFiches && const {'Patients', 'Produits', 'Personnel', 'Actes & prestations', 'Fournisseurs', 'Assureurs', 'Prescripteurs & exécutants', 'Analyses', 'Plan comptable'}.contains(titre)) return;
    if (droit != null && !autorise(droit)) return;
    final l = [
      for (final f in fiches)
        if (filtre(f)) f
    ].take(max).toList();
    if (l.isNotEmpty) groupes.add(GroupeRecherche(titre, [for (final f in l) vers(f)]));
  }

  // LA RECHERCHE NE FUIT PAS UNE VALEUR MASQUÉE : on ne cherche que dans l'identification minimale (code, nom, prénom — jamais une catégorie sensible) et le
  // détail d'une ligne n'affiche que ce que le profil a le droit de lire, par le même point que la fiche (`AccesSensible`). Aucun diagnostic, aucun résultat
  // d'analyse de patient n'est indexé ici ; les « Analyses » plus bas sont le catalogue tarifaire, pas des résultats.
  famille('Patients', magasin.collection('patients').actives, (p) => ok('${t(p['nom'])} ${t(p['prenom'])} ${t(p['code'])}'), 5,
      (p) => ResultatRecherche(
          label: '${t(p['nom'])} ${t(p['prenom'])}',
          detail: acces.peut('coordonnees') ? '${t(p['code'])}, ${t(p['quartier'])}' : t(p['code']),
          icone: 'user',
          ecran: 'm1-patients'),
      droit: 'm1-patients');
  famille('Produits', magasin.collection('produits').actives, (p) => ok('${t(p['designation'])} ${t(p['code'])}'), 5,
      (p) => ResultatRecherche(
          label: t(p['designation']), detail: '${t(p['code'])}, stock ${t(p['stock'])} ${t(p['unite'])}', icone: 'pill', ecran: 'm6-produits'),
      droit: 'm6-produits');
  famille('Personnel', magasin.collection('personnel').actives, (e) => ok('${t(e['nomComplet'])} ${t(e['matricule'])} ${t(e['poste'])}'), 5,
      (e) => ResultatRecherche(
          label: t(e['nomComplet']), detail: 'Mat. ${t(e['matricule'])}, ${t(e['poste'])}', icone: 'id-card', ecran: 'm10-personnel'),
      droit: 'm10-personnel');
  // Le catalogue administrable, pas la semence : un acte ajouté ou renommé dans cfg-tarifs se trouve par la recherche.
  famille('Actes & prestations', TarifsPoste.actes(magasin, aujourdhui: auj), (a) => ok('${t(a['libelle'])} ${t(a['secteur'])} ${t(a['code'])}'), 5,
      (a) => ResultatRecherche(
          label: t(a['libelle']), icone: 'stethoscope', detail: '${t(a['secteur'])}, ${_tarifCourt(a)}', ecran: 'cfg-tarifs', onglet: 'actes'),
      droit: 'cfg-tarifs');
  famille('Analyses', TarifsPoste.analyses(magasin, aujourdhui: auj), (a) => ok('${t(a['designation'])} ${t(a['categorie'])} ${t(a['code'])}'), 5,
      (a) => ResultatRecherche(
          label: t(a['designation']),
          icone: 'flask-conical',
          detail: '${t(a['categorie'])}, ${money(a['prix'], avecDevise: false)} · ${t(a['echantillon'])}',
          ecran: 'cfg-tarifs',
          onglet: 'analyses'),
      droit: 'cfg-tarifs');
  // Les fournisseurs et les prescripteurs se retrouvent par leur nom, sous le droit de leur écran.
  famille('Fournisseurs', magasin.collection('fournisseurs').actives, (f) => okTolerant('${t(f['nom'])} ${t(f['code'])}'), 5,
      (f) => ResultatRecherche(label: t(f['nom']), detail: t(f['code']), icone: 'truck', ecran: 'm7-fournisseurs'),
      droit: 'm7-fournisseurs');
  famille('Prescripteurs & exécutants', magasin.collection('soignants').actives, (s) => okTolerant('${t(s['nomComplet'])} ${t(s['poste'])}'), 5,
      (s) => ResultatRecherche(label: t(s['nomComplet']), detail: t(s['poste']), icone: 'user-round-cog', ecran: 'm14-soignants'),
      droit: 'm14-soignants');
  famille('Assureurs', magasin.collection('assureurs').actives, (a) => ok('${t(a['nom'])} ${t(a['sigle'])}'), 4,
      (a) => ResultatRecherche(
          label: t(a['nom']),
          detail: 'Convention ${a['convention'] == null || a['convention'] == '' ? 'non renseignée' : t(a['convention'])}',
          icone: 'shield',
          ecran: 'm9-compagnies'),
      droit: 'm9-compagnies');
  famille('Plan comptable', magasin.collection('comptes').actives, (c) => ok('${t(c['numero'])} ${t(c['intitule'])}'), 4,
      (c) => ResultatRecherche(label: '${t(c['numero'])} : ${t(c['intitule'])}', detail: 'SYSCOHADA', icone: 'book-open', ecran: 'm12-plan-comptable'),
      droit: 'm12-plan-comptable');
  return groupes;
}

/// Le modal « Recherche globale » (Ctrl K) : un champ, des résultats groupés par type, un clic ou la touche Entrée (premier résultat) ouvre la FICHE de l'élément par son identifiant, ou l'écran visé
/// (et l'onglet d'une rubrique). Les puces de type posent le filtre « Patients : ».
Future<void> ouvrirRechercheGlobale(
  BuildContext context, {
  required DonneesNavigation Function() nav,
  required String Function() role,
  required Magasin magasin,
  required void Function(ResultatRecherche resultat) aller,
}) =>
    afficherModale<void>(context,
        titre: 'Recherche globale',
        corps: _CorpsRecherche(nav: nav, role: role, magasin: magasin, aller: (r) {
          Navigator.of(context, rootNavigator: true).pop();
          aller(r);
        }));

class _CorpsRecherche extends StatefulWidget {
  const _CorpsRecherche({required this.nav, required this.role, required this.magasin, required this.aller});
  final DonneesNavigation Function() nav;
  final String Function() role;
  final Magasin magasin;
  final void Function(ResultatRecherche resultat) aller;

  @override
  State<_CorpsRecherche> createState() => _EtatRecherche();
}

class _EtatRecherche extends State<_CorpsRecherche> {
  final _ctl = TextEditingController();
  final _focus = FocusNode();
  String _q = '';

  // Les résultats se calculent au GESTE (saisie), jamais pendant la construction : le premier accès à une collection (le plan comptable assainit ses
  // doublons et journalise) écrit au journal, ce que la construction d'un widget ne doit pas déclencher.
  List<GroupeRecherche> _groupes = const [];

  void _saisie(String v) {
    final q = v.trim();
    setState(() {
      _q = v;
      _groupes = q.length < 2 ? const [] : rechercheGlobale(requete: q, role: widget.role(), nav: widget.nav(), magasin: widget.magasin, fiches: true);
    });
  }

  /// Entrée : ouvre le premier résultat affiché.
  void _ouvrirPremier() {
    for (final g in _groupes) {
      if (g.resultats.isNotEmpty) {
        widget.aller(g.resultats.first);
        return;
      }
    }
  }

  /// Une puce de type : « Patients : » devant ce qui est déjà saisi (un filtre déjà posé est remplacé).
  void _filtrer(TypeFiche t) {
    final reste = RechercheFiches.analyser(_ctl.text).terme;
    final texte = '${t.prefixe} : $reste';
    _ctl.value = TextEditingValue(text: texte, selection: TextSelection.collapsed(offset: texte.length));
    _saisie(texte);
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim();
    final groupes = _groupes;
    final filtre = RechercheFiches.analyser(q).filtre;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        key: const Key('recherche-champ'),
        controller: _ctl,
        focusNode: _focus,
        autofocus: true,
        onChanged: _saisie,
        onSubmitted: (_) => _ouvrirPremier(),
        decoration: const InputDecoration(
            isDense: true,
            border: OutlineInputBorder(),
            hintText: 'Patient, facture, fournisseur, médicament, acte, certificat, résultat, écran…',
            prefixIcon: Icon(LucideIcons.search, size: 16)),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 4, children: [
        for (final t in TypeFiche.values)
          ChoiceChip(
              key: Key('recherche-type:${t.code}'),
              label: Text(t.prefixe, style: const TextStyle(fontSize: 11)),
              selected: filtre == t,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (_) => _filtrer(t)),
      ]),
      const SizedBox(height: 12),
      if (q.length < 2)
        const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('Saisir au moins 2 caractères.', key: Key('recherche-vide'), style: TextStyle(color: JetonsShell.slate400, fontSize: 12))))
      else if (groupes.isEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('Aucun résultat pour « $q ».', key: const Key('recherche-aucun'), style: const TextStyle(color: JetonsShell.slate500, fontSize: 14))))
      else
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 384),
          child: ListView(shrinkWrap: true, children: [
            for (final g in groupes) ...[
              Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                  child: Text(g.groupe.toUpperCase(),
                      style: const TextStyle(color: JetonsShell.slate400, fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 0.8))),
              for (final r in g.resultats)
                InkWell(
                  key: Key('resultat:${r.ecran}${r.onglet != null ? '#${r.onglet}' : ''}:${r.label}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => widget.aller(r),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Row(children: [
                      Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(color: JetonsShell.slate100, borderRadius: BorderRadius.circular(8)),
                          child: Icon(icone(r.icone), size: 16, color: JetonsShell.slate500)),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r.label, overflow: TextOverflow.ellipsis, style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, fontWeight: FontWeight.w500)),
                        Text(r.detail, overflow: TextOverflow.ellipsis, style: const TextStyle(color: JetonsShell.slate500, fontSize: 12)),
                      ])),
                      if (r.type != null)
                        Container(
                            key: Key('pastille:${r.type!.code}'),
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: JetonsShell.slate100, borderRadius: BorderRadius.circular(10)),
                            child: Text(r.type!.libelle, style: const TextStyle(color: JetonsShell.slate600, fontSize: 10, fontWeight: FontWeight.w600))),
                      const Icon(LucideIcons.arrowRight, size: 16, color: JetonsShell.slate300),
                    ]),
                  ),
                ),
            ],
          ]),
        ),
    ]);
  }
}
