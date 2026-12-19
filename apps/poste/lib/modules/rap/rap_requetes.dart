import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m6/flux_commun.dart' show modaleSaisie;
import 'rap_commun.dart';

/// GÉNÉRATEUR DE REQUÊTES — VAGUE 3 (Direction, 06/12/2026, écran 17) : SOURCE (factures, actes facturés par service, consultations, stocks, personnel),
/// COLONNES, FILTRES multicritères (tous exigés), REGROUPEMENT, CALCULS (somme, moyenne, comptage), MODÈLE sauvegardé (collection `modelesRequetes`),
/// export CSV / Excel / PDF. Le moteur est au domaine (`rapExecuterRequete`).
///
/// Les droits sont respectés : une source dont l'écran producteur est fermé au profil est ABSENTE (et refusée en la nommant si un modèle la porte) ; le
/// personnel n'expose ni rémunération ni coordonnées. Seules les fiches ACTIVES sont lues.
const String rapColModelesRequetes = 'modelesRequetes';

/// Écriture d'un classeur Excel : injectable (aucun test n'ouvre une fenêtre système). Rend le chemin, ou `null` si l'agent annule.
class FichiersRequetes {
  FichiersRequetes._();
  static Future<String?> Function(String nom, List<int> octets) enregistrerXlsx = _natif;
  static void reinitialiser() => enregistrerXlsx = _natif;
  static Future<String?> _natif(String nom, List<int> octets) async {
    final f = await choisirFichierTelechargement(nom, extension: 'xlsx', libelle: 'Classeur Excel');
    if (f == null) return null;
    await f.writeAsBytes(octets, flush: true);
    return f.path;
  }
}

/// Les lignes d'une source, lues au magasin (fiches actives).
List<Map<String, Object?>> rapLignesSource(Magasin m, String source) => switch (source) {
      'factures' => m.collection('factures').actives,
      'actes' => rapLignesActes(m.collection('factures').actives, m.collection('actes').actives),
      'consultations' => m.collection('consultations').actives,
      'stocks' => m.collection('produits').actives,
      'personnel' => m.collection('personnel').actives,
      _ => const [],
    };

class CarteGenerateurRequetes extends StatefulWidget {
  const CarteGenerateurRequetes({super.key});
  @override
  State<CarteGenerateurRequetes> createState() => _CarteGenerateurRequetesState();
}

class _CarteGenerateurRequetesState extends State<CarteGenerateurRequetes> {
  String? _source;
  final List<String> _colonnes = [];
  final List<Map<String, Object?>> _filtres = [];
  String? _regroupement;
  final List<Map<String, Object?>> _calculs = [];
  RapResultat? _resultat;

  bool _ouverte(ContexteEcran c, String ecran) => c.ouvre?.call(ecran) ?? true;

  RapRequete get _requete => (source: _source ?? '', colonnes: [..._colonnes], filtres: [..._filtres], regroupement: _regroupement, calculs: [..._calculs]);

  void _choisirSource(String id) => setState(() {
        _source = id;
        _colonnes.clear();
        _filtres.clear();
        _calculs.clear();
        _regroupement = null;
        _resultat = null;
      });

  void _basculerCalcul(String fn, String? col) => setState(() {
        final i = _calculs.indexWhere((k) => k['fonction'] == fn && k['colonne'] == col);
        if (i >= 0) {
          _calculs.removeAt(i);
        } else {
          _calculs.add({'fonction': fn, if (col != null) 'colonne': col});
        }
        _resultat = null;
      });

  RapResultat? _executer(BuildContext ctx) {
    final c = ContexteEcran.of(ctx);
    final refus = rapRefusRequete(_requete, sourceOuverte: (e) => _ouverte(c, e));
    if (refus != null) {
      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: 'Code ${refus.code}. ${refus.geste}');
      return null;
    }
    final r = rapExecuterRequete(_requete, rapLignesSource(c.magasin, _source!));
    setState(() => _resultat = r);
    return r;
  }

  Future<void> _ajouterFiltre(BuildContext ctx, RapSourceRequete s) => modaleSaisie(ctx,
          titre: 'Ajouter un filtre',
          sousTitre: 'Tous les filtres s’appliquent ensemble. Une date se saisit AAAA-MM-JJ.',
          libelleOk: 'Ajouter',
          icone: LucideIcons.filter,
          taille: TailleModale.sm,
          champs: [
            ChampDef(nom: 'colonne', libelle: 'Colonne', type: TypeChamp.select, requis: true, options: [for (final k in s.colonnes) OptionChamp(k.cle, k.libelle)]),
            ChampDef(nom: 'operateur', libelle: 'Opérateur', type: TypeChamp.select, requis: true, options: [for (final o in rapOperateurs) OptionChamp(o.$1, o.$2)]),
            const ChampDef(nom: 'valeur', libelle: 'Valeur', requis: true),
          ],
          surValider: (v) {
            setState(() {
              _filtres.add({'colonne': '${v['colonne']}', 'operateur': '${v['operateur']}', 'valeur': '${v['valeur']}'.trim()});
              _resultat = null;
            });
            return true;
          });

  Future<void> _sauvegarder(BuildContext ctx) {
    final c = ContexteEcran.of(ctx);
    return modaleSaisie(ctx,
        titre: 'Enregistrer le modèle de requête',
        libelleOk: 'Enregistrer',
        icone: LucideIcons.save,
        taille: TailleModale.sm,
        champs: const [ChampDef(nom: 'nom', libelle: 'Nom du modèle', requis: true)],
        surValider: (v) {
          final col = c.magasin.collection(rapColModelesRequetes);
          final refus = rapRefusRequete(_requete, sourceOuverte: (e) => _ouverte(c, e)) ?? rapRefusModeleRequete('${v['nom']}', col.actives, auteur: acteurNom(c));
          if (refus != null) {
            ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: 'Code ${refus.code}. ${refus.geste}');
            return false;
          }
          final r = col.inserer({'nom': '${v['nom']}'.trim(), ...rapRequeteVersFiche(_requete), 'creePar': acteurNom(c), 'creeLe': c.aujourdhui.toIso8601String()}, prefixe: 'REQ');
          ToastsSigh.afficher(ctx, 'Modèle « ${'${v['nom']}'.trim()} » enregistré.', type: TypeToast.succes, annuler: r.annuler);
          return true;
        });
  }

  void _charger(BuildContext ctx, Fiche m) {
    final c = ContexteEcran.of(ctx);
    final r = rapRequeteDepuis(m);
    final s = rapSourceParId(r.source);
    if (s == null || !_ouverte(c, s.ecran)) {
      ToastsSigh.afficher(ctx, 'La source de ce modèle est fermée à votre profil.', type: TypeToast.erreur, detail: 'Code SOURCE_FERMEE. Demander l’accès à l’écran producteur.');
      return;
    }
    setState(() {
      _source = r.source;
      _colonnes
        ..clear()
        ..addAll(r.colonnes);
      _filtres
        ..clear()
        ..addAll(r.filtres);
      _regroupement = r.regroupement;
      _calculs
        ..clear()
        ..addAll(r.calculs);
      _resultat = null;
    });
    ToastsSigh.afficher(ctx, 'Modèle « ${m['nom']} » chargé.', type: TypeToast.info);
  }

  String _titre() => 'Requête — ${rapSourceParId(_source ?? '')?.libelle ?? ''}';

  Future<void> _csv(BuildContext ctx) async {
    final r = _resultat ?? _executer(ctx);
    if (r == null) return;
    final c = ContexteEcran.of(ctx);
    try {
      final chemin = await ImpressionPoste.enregistrerTexte(r.csv(), 'requete-${_source ?? ''}.csv');
      if (!ctx.mounted) return;
      if (chemin == null) return ToastsSigh.afficher(ctx, 'Export annulé : rien n’a été écrit.', type: TypeToast.info);
      c.magasin.journaliser('Export', 'RAP', 'Requête', _titre(), null, {'format': 'CSV', 'lignes': r.lignes.length});
      ToastsSigh.afficher(ctx, 'Résultat exporté (CSV).', type: TypeToast.succes, detail: chemin);
    } catch (e) {
      if (ctx.mounted) ToastsSigh.afficher(ctx, 'Écriture impossible.', type: TypeToast.erreur, detail: '$e');
    }
  }

  Future<void> _excel(BuildContext ctx) async {
    final r = _resultat ?? _executer(ctx);
    if (r == null) return;
    final c = ContexteEcran.of(ctx);
    CelluleXlsx cel(Object? v) => v == null ? const CelluleVide() : (v is num ? CelluleNombre(v) : CelluleTexte('$v'));
    final octets = ecrireXlsx(feuille: 'Requête', entetes: r.entetes, lignes: [
      for (final l in r.lignes) [for (final v in l) cel(v)],
      if (r.totaux != null) [for (final v in r.totaux!) cel(v)],
    ], maintenant: c.aujourdhui);
    try {
      final chemin = await FichiersRequetes.enregistrerXlsx('requete-${_source ?? ''}', octets);
      if (!ctx.mounted) return;
      if (chemin == null) return ToastsSigh.afficher(ctx, 'Export annulé : rien n’a été écrit.', type: TypeToast.info);
      c.magasin.journaliser('Export', 'RAP', 'Requête', _titre(), null, {'format': 'Excel', 'lignes': r.lignes.length});
      ToastsSigh.afficher(ctx, 'Résultat exporté (Excel).', type: TypeToast.succes, detail: chemin);
    } catch (e) {
      if (ctx.mounted) ToastsSigh.afficher(ctx, 'Écriture impossible.', type: TypeToast.erreur, detail: '$e');
    }
  }

  PieceA4 _piece(ContexteEcran c, RapResultat r) {
    final s = rapSourceParId(_source!)!;
    String lib(String cle) => s.colonnes.where((k) => k.cle == cle).firstOrNull?.libelle ?? cle;
    return PieceA4(
      titre: _titre(),
      reference: rapReference(c),
      utilisateur: acteurNom(c),
      edite: c.aujourdhui,
      paysage: r.entetes.length > 6,
      filtres: [
        for (final f in _filtres) (lib('${f['colonne']}'), '${rapOperateurs.firstWhere((o) => o.$1 == f['operateur'], orElse: () => ('', '')).$2} ${f['valeur']}'),
        if (_regroupement != null) ('Regroupement', lib(_regroupement!)),
      ],
      tableaux: [
        TableauEtat(colonnes: [
          for (final (i, e) in r.entetes.indexed) ColonneEtat(libelle: e, droite: r.types[i] == 'nombre', valeur: (x) => x['c$i']),
        ], lignes: [
          for (final l in r.lignes) {for (final (i, v) in l.indexed) 'c$i': rapValeurTexte(v)},
          if (r.totaux != null) {for (final (i, v) in r.totaux!.indexed) 'c$i': rapValeurTexte(v)},
        ]),
      ],
    );
  }

  Future<void> _pdf(BuildContext ctx) async {
    final r = _resultat ?? _executer(ctx);
    if (r == null) return;
    await rapApercu(ctx, _piece(ContexteEcran.of(ctx), r));
  }

  Widget _puce(String libelle, bool choisi, VoidCallback surTap, {Key? key}) => Padding(
      padding: const EdgeInsets.only(right: 6, bottom: 6),
      child: FilterChip(key: key, label: Text(libelle, style: const TextStyle(fontSize: 12)), selected: choisi, onSelected: (_) => surTap(), showCheckmark: true));

  Widget _titreSection(String t) => Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Text(t, style: const TextStyle(color: JetonsShell.slate700, fontSize: 12, fontWeight: FontWeight.w600)));

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final sources = [for (final s in rapSourcesRequete) if (_ouverte(c, s.ecran)) s];
    final s = rapSourceParId(_source ?? '');
    final modeles = c.magasin.collection(rapColModelesRequetes);
    return CarteSigh(
        titre: 'Générateur de requêtes',
        child: ListenableBuilder(
            listenable: modeles,
            builder: (context, _) {
              final mes = [for (final m in modeles.actives) if (m['creePar'] == acteurNom(c)) m];
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const NoteSigh(
                    'Choisir une source, des colonnes, des filtres, un regroupement et des calculs. Seules les sources dont l’écran vous est ouvert sont proposées ; les fiches archivées ne sont pas lues.',
                    icone: LucideIcons.table2),
                _titreSection('Source'),
                if (sources.isEmpty)
                  const Text('Aucune source ouverte à votre profil.', style: TextStyle(color: JetonsShell.slate500, fontSize: 12))
                else
                  Wrap(children: [for (final x in sources) _puce(x.libelle, _source == x.id, () => _choisirSource(x.id), key: Key('req:source:${x.id}'))]),
                if (s != null) ...[
                  _titreSection('Colonnes'),
                  Wrap(children: [
                    for (final k in s.colonnes)
                      _puce(k.libelle, _colonnes.contains(k.cle), () => setState(() {
                            _colonnes.contains(k.cle) ? _colonnes.remove(k.cle) : _colonnes.add(k.cle);
                            _resultat = null;
                          }), key: Key('req:col:${k.cle}'))
                  ]),
                  _titreSection('Filtres (tous exigés)'),
                  Wrap(children: [
                    for (final (i, f) in _filtres.indexed)
                      Padding(
                          padding: const EdgeInsets.only(right: 6, bottom: 6),
                          child: InputChip(
                              label: Text('${s.colonnes.where((k) => k.cle == f['colonne']).firstOrNull?.libelle ?? f['colonne']} ${rapOperateurs.firstWhere((o) => o.$1 == f['operateur'], orElse: () => ('', '')).$2} « ${f['valeur']} »',
                                  style: const TextStyle(fontSize: 12)),
                              onDeleted: () => setState(() {
                                    _filtres.removeAt(i);
                                    _resultat = null;
                                  }))),
                    BoutonSigh(libelle: 'Ajouter un filtre', icone: LucideIcons.filter, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _ajouterFiltre(context, s)),
                  ]),
                  _titreSection('Regroupement'),
                  Wrap(children: [
                    _puce('Aucun', _regroupement == null, () => setState(() {
                          _regroupement = null;
                          _resultat = null;
                        }), key: const Key('req:grp:aucun')),
                    for (final k in s.colonnes)
                      if (k.type != 'nombre')
                        _puce(k.libelle, _regroupement == k.cle, () => setState(() {
                              _regroupement = k.cle;
                              _resultat = null;
                            }), key: Key('req:grp:${k.cle}')),
                  ]),
                  _titreSection('Calculs'),
                  Wrap(children: [
                    _puce('Comptage', _calculs.any((k) => k['fonction'] == 'comptage'), () => _basculerCalcul('comptage', null), key: const Key('req:calc:comptage')),
                    for (final k in s.colonnes)
                      if (k.type == 'nombre') ...[
                        _puce('Somme — ${k.libelle}', _calculs.any((x) => x['fonction'] == 'somme' && x['colonne'] == k.cle), () => _basculerCalcul('somme', k.cle), key: Key('req:calc:somme:${k.cle}')),
                        _puce('Moyenne — ${k.libelle}', _calculs.any((x) => x['fonction'] == 'moyenne' && x['colonne'] == k.cle), () => _basculerCalcul('moyenne', k.cle), key: Key('req:calc:moyenne:${k.cle}')),
                      ],
                  ]),
                ],
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  BoutonSigh(key: const Key('req:executer'), libelle: 'Exécuter la requête', icone: LucideIcons.play, onPressed: () => _executer(context)),
                  if (s != null) BoutonSigh(libelle: 'Enregistrer le modèle', icone: LucideIcons.save, variante: VarianteBouton.secondaire, onPressed: () => _sauvegarder(context)),
                  if (_resultat != null && peutExporterTableau(c)) ...[
                    BoutonSigh(key: const Key('req:csv'), libelle: 'CSV', icone: LucideIcons.fileText, variante: VarianteBouton.secondaire, onPressed: () => _csv(context)),
                    BoutonSigh(key: const Key('req:excel'), libelle: 'Excel', icone: LucideIcons.fileSpreadsheet, variante: VarianteBouton.secondaire, onPressed: () => _excel(context)),
                  ],
                  if (_resultat != null) BoutonSigh(key: const Key('req:pdf'), libelle: 'PDF', icone: LucideIcons.printer, variante: VarianteBouton.secondaire, onPressed: () => _pdf(context)),
                ]),
                if (mes.isNotEmpty) ...[
                  _titreSection('Mes modèles de requête'),
                  Wrap(children: [
                    for (final m in mes)
                      Padding(
                          padding: const EdgeInsets.only(right: 6, bottom: 6),
                          child: ActionChip(
                              avatar: const Icon(LucideIcons.folderOpen, size: 14),
                              label: Text('${m['nom']}', style: const TextStyle(fontSize: 12)),
                              tooltip: 'Charger le modèle',
                              onPressed: () => _charger(context, m))),
                  ]),
                ],
                if (_resultat != null) ...[const SizedBox(height: 12), _tableResultat(_resultat!)],
              ]);
            }));
  }

  Widget _tableResultat(RapResultat r) {
    String cellule(Object? v) => v is num ? (v is double ? rapValeurTexte(v) : nombre(v)) : '${v ?? ''}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${nombre(r.lues)} fiche(s) retenue(s).', key: const Key('req:compte'), style: const TextStyle(color: JetonsShell.slate500, fontSize: 12)),
      const SizedBox(height: 6),
      MiniTableauSigh(colonnes: [
        for (final (i, e) in r.entetes.indexed) ColonneMini(e, (l) => '${l['c$i'] ?? ''}', droite: r.types[i] == 'nombre'),
      ], lignes: [
        for (final l in r.lignes.take(200)) {for (final (i, v) in l.indexed) 'c$i': cellule(v)},
        if (r.totaux != null) {for (final (i, v) in r.totaux!.indexed) 'c$i': cellule(v)},
      ], vide: 'Aucune fiche ne répond aux filtres.'),
      if (r.lignes.length > 200)
        Text('Affichage limité aux 200 premières lignes ; l’export contient les ${nombre(r.lignes.length)} lignes.', style: const TextStyle(color: JetonsShell.slate500, fontSize: 12)),
    ]);
  }
}
