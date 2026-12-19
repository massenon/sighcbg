import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart' show pieceComplete;
import '../../impression/pdf.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'cr_commun.dart' show consulterCR, pieceCR;
import 'img_commun.dart';

bool _vrai(Object? v) => v != null && v != '' && v != 0 && v != false;

/// Un cliché est conservé en `data:` URL (comme la maquette : aucun fichier hors du magasin, rien à perdre à la coupure).
Uint8List? octetsDuCliche(Object? dataUrl) {
  final s = '${dataUrl ?? ''}';
  final i = s.indexOf(',');
  if (!s.startsWith('data:') || i < 0) return null;
  try {
    return base64Decode(s.substring(i + 1));
  } catch (_) {
    return null;
  }
}

/// L'extension d'un cliché, lue sur son type (`data:image/png;…`).
String extensionDuCliche(Object? dataUrl) {
  final s = '${dataUrl ?? ''}';
  if (s.startsWith('data:image/jpeg')) return 'jpg';
  if (s.startsWith('data:image/webp')) return 'webp';
  return 'png';
}

const _typesImage = {
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'webp': 'image/webp'
};

/// TÉLÉCHARGEMENT d'une image ou d'une archive d'examen (Direction, 06/12/2026) : la fenêtre « Enregistrer sous » s'ouvre sur « Téléchargements », l'agent choisit le dossier et
/// le nom ; `null` s'il annule (rien n'est écrit). Injectable : aucun test ne dépend d'une fenêtre système. Une écriture impossible LÈVE (l'écran la dit).
class TelechargementImagerie {
  TelechargementImagerie._();
  static Future<String?> Function(List<int> octets, String nom, String extension) enregistrer = (octets, nom, extension) async {
    final f = await choisirFichierTelechargement(nom, extension: extension, libelle: extension == 'zip' ? 'Archive ZIP' : 'Image');
    if (f == null) return null;
    await f.writeAsBytes(octets);
    return f.path;
  };
}

Future<void> _telecharger(BuildContext ctx, List<int> octets, String nom, String extension, String quoi) async {
  try {
    final chemin = await TelechargementImagerie.enregistrer(octets, nom, extension);
    if (!ctx.mounted) return;
    if (chemin == null) {
      ToastsSigh.afficher(ctx, 'Téléchargement annulé : aucun fichier n’a été écrit.', type: TypeToast.info);
    } else {
      ToastsSigh.afficher(ctx, '$quoi téléchargé${quoi.endsWith('e') ? 'e' : ''}.', type: TypeToast.succes, detail: chemin);
    }
  } catch (e) {
    if (ctx.mounted) ToastsSigh.afficher(ctx, 'Téléchargement impossible : le fichier n’a pas pu être écrit.', type: TypeToast.erreur, detail: '$e');
  }
}

/// Les clichés d'un MÊME EXAMEN : ceux du même compte rendu, sinon de la même demande, sinon du même patient, du même examen et du même jour.
List<Fiche> clichesDeLExamen(Iterable<Fiche> cliches, Fiche r) {
  String jour(Object? v) => '${v ?? ''}'.length >= 10 ? '$v'.substring(0, 10) : '';
  return [
    for (final x in cliches)
      if (x['statut'] != 'archive' &&
          (_vrai(r['crReference'])
              ? x['crReference'] == r['crReference']
              : (_vrai(r['demandeImagerieId'])
                  ? x['demandeImagerieId'] == r['demandeImagerieId']
                  : (x['patientCode'] == r['patientCode'] && x['examen'] == r['examen'] && jour(x['date']) == jour(r['date'])))))
        x
  ];
}

/// L'ARCHIVE d'un examen : ses clichés, le compte rendu en PDF s'il est lié, et un sommaire. ZIP écrit par « Enregistrer sous ».
Future<void> telechargerArchiveExamen(BuildContext ctx, Fiche r) async {
  final c = ContexteEcran.of(ctx);
  final m = c.magasin;
  final cliches = clichesDeLExamen(m.collection('clichesImagerie').actives, r);
  final archive = Archive();
  final sommaire = StringBuffer('Examen : ${r['examen']}\nPatient : ${r['patient']} (${r['patientCode'] ?? ''})\n');
  for (final (i, x) in cliches.indexed) {
    final o = octetsDuCliche(x['fichier']);
    if (o == null) continue;
    final nom = 'cliche-${(i + 1).toString().padLeft(2, '0')}.${extensionDuCliche(x['fichier'])}';
    archive.addFile(ArchiveFile.bytes(nom, o));
    sommaire.writeln('$nom — ${texteDate(x['date'])}${_vrai(x['legende']) ? ' — ${x['legende']}' : ''}');
  }
  final cr = _vrai(r['crReference']) ? m.collection('resultatsImagerie').actives.where((x) => x['reference'] == r['crReference']).firstOrNull : null;
  if (cr != null) {
    try {
      final p = await PolicesPdf.charger();
      if (!ctx.mounted) return;
      final piece = pieceComplete(ctx, pieceCR(m, cr, utilisateur: acteur(c).nom, edite: c.aujourdhui, reference: '${cr['reference']}'));
      archive.addFile(ArchiveFile.bytes('compte-rendu-${nomFichierPropre('${cr['reference']}')}.pdf', await pdfA4(piece, p)));
      sommaire.writeln('Compte rendu : ${cr['reference']}');
    } catch (e) {
      sommaire.writeln('Compte rendu ${cr['reference']} : PDF non produit ($e)');
    }
  } else {
    sommaire.writeln('Aucun compte rendu lié.');
  }
  archive.addFile(ArchiveFile.bytes('sommaire.txt', utf8.encode(sommaire.toString())));
  if (!ctx.mounted) return;
  await _telecharger(ctx, ZipEncoder().encode(archive), 'examen-${r['patientCode'] ?? ''}-${r['examen'] ?? ''}', 'zip', 'Archive');
}

/// Le compte rendu lié d'un cliché, s'il existe.
Fiche? crDuCliche(Magasin m, Fiche r) =>
    _vrai(r['crReference']) ? m.collection('resultatsImagerie').actives.where((x) => x['reference'] == r['crReference']).firstOrNull : null;

/// Le réalisateur d'un cliché : celui de son compte rendu, à défaut l'agent qui l'a déposé.
String realisateurDuCliche(Magasin m, Fiche r) => '${crDuCliche(m, r)?['realisateur'] ?? r['deposePar'] ?? ''}';

/// La modalité d'un cliché, lue au catalogue par l'examen (libellé porté par le cliché).
String modaliteDuCliche(Magasin m, Fiche r) {
  final ex = catalogueExamens(m).where((x) => x['label'] == r['examen'] || x['code'] == r['examenCode']).firstOrNull;
  return ex == null ? '' : modaliteDemandeDeExamen(catalogueExamens(m), ex['code']);
}

/// `m2-echographie-galerie` — « Galerie des clichés » : les clichés conservés au poste, rattachés au patient et au compte rendu. L'archivage est
/// logique (RG-14) : rien ne s'efface. Conservation locale, mêmes précautions de taille que les documents du dossier (deux mégaoctets).
/// Direction, 06/12/2026 : filtres (patient, modalité, examen, période, réalisateur), visionneuse (zoom, contraste), comparaison de deux clichés, téléchargement de l'image ou
/// de l'archive de l'examen (« Enregistrer sous »), ouverture du compte rendu lié.
class EcranGalerieClichesImagerie extends StatefulWidget with EcranMaquette {
  const EcranGalerieClichesImagerie({super.key});

  @override
  String get titre => 'Galerie des clichés';

  @override
  String get description =>
      'Les clichés d’échographie conservés au poste, rattachés au patient et au compte rendu.';

  @override
  String get regle =>
      'Un cliché se rattache à un patient et, si possible, à son compte rendu : une image orpheline ne se retrouve plus. Conservation locale, mêmes précautions de taille que les documents du dossier — au-delà de deux mégaoctets, le stockage du navigateur sature vite. L’archivage est logique : rien ne s’efface.';

  @override
  State<EcranGalerieClichesImagerie> createState() => _EtatGalerie();
}

class _EtatGalerie extends State<EcranGalerieClichesImagerie> {
  String _patient = '', _modalite = '', _examen = '', _periode = '', _realisateur = '';
  final List<String> _comparer = [];

  /// Les filtres vivent dans UN contrôleur gardé par l'écran (une liste déroulante ouverte survit à une reconstruction) ; il n'est recréé que si les choix proposés changent.
  ControleurFormulaire? _filtres;
  String _signature = '';

  ControleurFormulaire _controleurFiltres(List<ChampDef> champs) {
    final sig = [for (final c in champs) '${c.nom}:${[for (final o in c.options) o.valeur].join('|')}'].join(';');
    if (_filtres != null && sig == _signature) return _filtres!;
    final ancien = _filtres;
    _signature = sig;
    _filtres = ControleurFormulaire(champs, {'patient': _patient, 'modalite': _modalite, 'examen': _examen, 'periode': _periode, 'realisateur': _realisateur})
      ..addListener(() {
        final f = _filtres!;
        setState(() {
          _patient = '${f['patient'] ?? ''}';
          _modalite = '${f['modalite'] ?? ''}';
          _examen = '${f['examen'] ?? ''}';
          _periode = '${f['periode'] ?? ''}';
          _realisateur = '${f['realisateur'] ?? ''}';
        });
      });
    if (ancien != null) WidgetsBinding.instance.addPostFrameCallback((_) => ancien.dispose());
    return _filtres!;
  }

  @override
  void dispose() {
    _filtres?.dispose();
    super.dispose();
  }

  bool _garde(Magasin m, Fiche r, DateTime aujourdhui) =>
      (_patient.isEmpty || '${r['patientCode']}' == _patient) &&
      (_modalite.isEmpty || modaliteDuCliche(m, r) == _modalite) &&
      (_examen.isEmpty || '${r['examen']}' == _examen) &&
      (_periode.isEmpty || dansPeriodeImagerie(r['date'], _periode, aujourdhui)) &&
      (_realisateur.isEmpty || realisateurDuCliche(m, r) == _realisateur);

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection('clichesImagerie');
    return ListenableBuilder(
      listenable: Listenable.merge([col, m.collection('resultatsImagerie')]),
      builder: (context, _) {
        final rows = col.actives;
        final s = statsGalerie(rows);
        final tous = clichesRecentsDabord(rows);
        final tries = [for (final r in tous) if (_garde(m, r, c.aujourdhui)) r];
        List<OptionChamp> distinctes(Iterable<String> v) => [const OptionChamp('', 'Tous'), for (final x in ({...v}..remove('')).toList()..sort(comparerNaturel)) OptionChamp(x)];
        ChampDef filtre(String cle, String libelle, List<OptionChamp> options) =>
            ChampDef(nom: cle, libelle: libelle, type: TypeChamp.select, requis: true, col: ColChamp.tiers, options: options);
        final filtres = _controleurFiltres([
          filtre('patient', 'Patient', [
            const OptionChamp('', 'Tous'),
            for (final e in {for (final r in tous) '${r['patientCode']}': '${r['patient']}'}.entries) OptionChamp(e.key, '${e.key} — ${e.value}')
          ]),
          filtre('modalite', 'Modalité', [const OptionChamp('', 'Toutes'), for (final x in modalitesDemandeImagerie) OptionChamp(x.code, x.libelle)]),
          filtre('examen', 'Examen', distinctes([for (final r in tous) '${r['examen'] ?? ''}'])),
          filtre('periode', 'Date', [const OptionChamp('', 'Toutes'), ...plagesCalendrierImagerie]),
          filtre('realisateur', 'Réalisé par', distinctes([for (final r in tous) realisateurDuCliche(m, r)])),
        ]);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Clichés conservés',
                    valeur: nombre(s.conserves),
                    icone: LucideIcons.images),
                KpiSigh(
                    libelle: 'Patients concernés',
                    valeur: nombre(s.patients),
                    icone: LucideIcons.users,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: 'Liés à un compte rendu',
                    valeur: nombre(s.lies),
                    icone: LucideIcons.fileCheck2,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Sans compte rendu lié',
                    valeur: nombre(s.sansLien),
                    icone: LucideIcons.circleHelp,
                    ton: TonSigh.neutre),
              ]),
              const SizedBox(height: 16),
              Container(
                  decoration: decorationCarte(),
                  padding: const EdgeInsets.all(20),
                  child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
                    if (c.droit.editer)
                      BoutonSigh(
                          libelle: 'Ajouter un cliché',
                          icone: LucideIcons.imagePlus,
                          taille: TailleBouton.sm,
                          onPressed: () => ajouterCliche(context, c)),
                    SizedBox(key: const Key('img:galerie:filtres'), width: 900, child: FormulaireSigh(controleur: filtres)),
                    if (_comparer.length == 2)
                      BoutonSigh(
                          key: const Key('img:galerie:comparer'),
                          libelle: 'Comparer les deux clichés',
                          icone: LucideIcons.columns2,
                          taille: TailleBouton.sm,
                          onPressed: () => _ouvrirComparaison(context, [for (final id in _comparer) col.parId(id)].whereType<Fiche>().toList())),
                    if (_comparer.length == 1)
                      const Text('Choisir un second cliché à comparer.', style: TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12)),
                  ])),
              const SizedBox(height: 16),
              if (tous.isEmpty)
                const CarteSigh(
                    titre: 'Galerie',
                    child: VideSigh(
                        'Aucun cliché conservé. Les images s’ajoutent depuis ce poste, rattachées au patient.',
                        icone: LucideIcons.images))
              else if (tries.isEmpty)
                const CarteSigh(titre: 'Galerie', child: VideSigh('Aucun cliché ne répond aux filtres choisis.', icone: LucideIcons.filterX))
              else
                LayoutBuilder(builder: (_, k) {
                  final n = k.maxWidth >= 1024 ? 3 : (k.maxWidth >= 640 ? 2 : 1);
                  final l = (k.maxWidth - 16 * (n - 1)) / n;
                  return Wrap(spacing: 16, runSpacing: 16, children: [
                    for (final r in tries)
                      SizedBox(
                          width: l,
                          child: _CarteCliche(
                              cliche: r,
                              cr: crDuCliche(m, r),
                              choisi: _comparer.contains(r['id']),
                              basculerComparaison: () => setState(() {
                                    if (_comparer.contains(r['id'])) {
                                      _comparer.remove(r['id']);
                                    } else {
                                      if (_comparer.length == 2) _comparer.removeAt(0);
                                      _comparer.add('${r['id']}');
                                    }
                                  }),
                              archiver: c.droit.editer
                                  ? () => _archiver(context, col, r)
                                  : null)),
                  ]);
                }),
            ]);
      },
    );
  }

  Future<void> _archiver(
      BuildContext ctx, CollectionMagasin col, Fiche r) async {
    final ok = await confirmerSigh(ctx,
        titre: 'Archiver ce cliché ?',
        message:
            'Archivage logique : le cliché reste restaurable depuis la Corbeille.',
        libelleOk: 'Archiver',
        dangereux: true);
    if (!ok || !ctx.mounted) return;
    col.archiver(r['id']);
    _comparer.remove(r['id']);
    ToastsSigh.afficher(ctx, 'Cliché archivé.', type: TypeToast.succes);
  }

  void _ouvrirComparaison(BuildContext ctx, List<Fiche> deux) => afficherModale<void>(ctx,
      titre: 'Comparer deux clichés',
      sousTitre: [for (final r in deux) '${r['patient']} — ${r['examen']} (${texteDate(r['date'])})'].join('  |  '),
      taille: TailleModale.xl,
      corps: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, r) in deux.indexed) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: _Visionneuse(key: Key('img:comparer:$i'), cliche: r, hauteur: 480)),
        ],
      ]),
      pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
}

/// La VISIONNEUSE d'un cliché : zoom (boutons, molette, pincement) et contraste réglables ; rien n'est écrit, l'image conservée ne change pas.
class _Visionneuse extends StatefulWidget {
  const _Visionneuse({super.key, required this.cliche, this.hauteur = 560});
  final Fiche cliche;
  final double hauteur;
  @override
  State<_Visionneuse> createState() => _EtatVisionneuse();
}

class _EtatVisionneuse extends State<_Visionneuse> {
  final _transfo = TransformationController();
  double _zoom = 1;
  double _contraste = 1;

  @override
  void dispose() {
    _transfo.dispose();
    super.dispose();
  }

  void _zoomer(double z) => setState(() {
        _zoom = z.clamp(1, 8);
        _transfo.value = Matrix4.diagonal3Values(_zoom, _zoom, 1);
      });

  /// La matrice de contraste autour du gris moyen (128) : 1 = l'image telle qu'acquise.
  List<double> get _matrice {
    final k = _contraste;
    final t = 128 * (1 - k);
    return [k, 0, 0, 0, t, 0, k, 0, 0, t, 0, 0, k, 0, t, 0, 0, 0, 1, 0];
  }

  @override
  Widget build(BuildContext context) {
    final octets = octetsDuCliche(widget.cliche['fichier']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        BoutonIcone(key: const Key('img:vision:zoom+'), icone: LucideIcons.zoomIn, libelle: 'Agrandir', onPressed: () => _zoomer(_zoom * 1.5)),
        BoutonIcone(key: const Key('img:vision:zoom-'), icone: LucideIcons.zoomOut, libelle: 'Réduire', onPressed: () => _zoomer(_zoom / 1.5)),
        BoutonIcone(key: const Key('img:vision:contraste+'), icone: LucideIcons.sunMedium, libelle: 'Plus de contraste', onPressed: () => setState(() => _contraste = (_contraste + 0.2).clamp(0.2, 3))),
        BoutonIcone(key: const Key('img:vision:contraste-'), icone: LucideIcons.sunDim, libelle: 'Moins de contraste', onPressed: () => setState(() => _contraste = (_contraste - 0.2).clamp(0.2, 3))),
        BoutonIcone(
            key: const Key('img:vision:reinit'),
            icone: LucideIcons.rotateCcw,
            libelle: 'Image d’origine',
            onPressed: () => setState(() {
                  _contraste = 1;
                  _zoomer(1);
                })),
        Text('Zoom ×${_zoom.toStringAsFixed(1)} · contraste ×${_contraste.toStringAsFixed(1)}',
            key: const Key('img:vision:etat'), style: const TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12)),
      ]),
      const SizedBox(height: 8),
      Container(
        height: widget.hauteur,
        color: JetonsShell.slate900,
        child: octets == null
            ? const Center(child: Text('Image illisible.', style: TextStyle(color: JetonsShell.slate200, fontSize: 12)))
            : InteractiveViewer(
                transformationController: _transfo,
                minScale: 1,
                maxScale: 8,
                onInteractionEnd: (_) => setState(() => _zoom = _transfo.value.getMaxScaleOnAxis()),
                child: ColorFiltered(
                    colorFilter: ColorFilter.matrix(_matrice),
                    child: Image.memory(octets, fit: BoxFit.contain, semanticLabel: 'Cliché — ${widget.cliche['examen']}', errorBuilder: (_, __, ___) => const SizedBox()))),
      ),
    ]);
  }
}

/// La visionneuse en grand (modale la plus large du kit).
void ouvrirVisionneuse(BuildContext ctx, Fiche r) => afficherModale<void>(ctx,
    titre: '${r['examen']} — ${r['patient']}',
    sousTitre: '${texteDate(r['date'])}${_vrai(r['legende']) ? ' — ${r['legende']}' : ''}',
    taille: TailleModale.xl,
    corps: _Visionneuse(key: const Key('img:visionneuse'), cliche: r),
    pied: (fermer) => [
          BoutonSigh(
              libelle: 'Télécharger l’image',
              icone: LucideIcons.download,
              variante: VarianteBouton.secondaire,
              onPressed: () => telechargerCliche(ctx, r)),
          BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer),
        ]);

/// Télécharge l'image d'un cliché (« Enregistrer sous »).
Future<void> telechargerCliche(BuildContext ctx, Fiche r) async {
  final o = octetsDuCliche(r['fichier']);
  if (o == null) {
    ToastsSigh.afficher(ctx, 'Image illisible : rien à télécharger.', type: TypeToast.erreur);
    return;
  }
  await _telecharger(ctx, o, 'cliche-${r['patientCode'] ?? ''}-${r['examen'] ?? ''}', extensionDuCliche(r['fichier']), 'Image');
}

class _CarteCliche extends StatelessWidget {
  const _CarteCliche({required this.cliche, this.cr, this.archiver, required this.choisi, required this.basculerComparaison});
  final Fiche cliche;
  final Fiche? cr;
  final VoidCallback? archiver;
  final bool choisi;
  final VoidCallback basculerComparaison;

  @override
  Widget build(BuildContext context) {
    final r = cliche;
    final octets = octetsDuCliche(r['fichier']);
    return Container(
      key: Key('img:cliche:${r['id']}'),
      decoration: decorationCarte(),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: octets == null ? null : () => ouvrirVisionneuse(context, r),
          child: Container(
              height: 176,
              color: JetonsShell.slate100,
              child: octets == null
                  ? null
                  : Image.memory(octets,
                      fit: BoxFit.contain,
                      semanticLabel: 'Cliché — ${r['examen']}',
                      errorBuilder: (_, __, ___) => const SizedBox())),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${r['patient']}',
                    style: const TextStyle(
                        color: JetonsShell.slate800,
                        fontSize: 14,
                        height: 20 / 14,
                        fontWeight: FontWeight.w500)),
                const SizedBox(height: 4),
                Text('${r['examen']} — ${texteDate(r['date'])}',
                    style: const TextStyle(
                        color: JetonsShell.slate500,
                        fontSize: 12,
                        height: 16 / 12)),
                if (_vrai(r['legende'])) ...[
                  const SizedBox(height: 4),
                  Text('${r['legende']}',
                      style: const TextStyle(
                          color: JetonsShell.slate600,
                          fontSize: 12,
                          height: 16 / 12)),
                ],
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _vrai(r['crReference'])
                            ? Text('${r['crReference']}',
                                style: const TextStyle(
                                    fontFamily: 'LiberationMono',
                                    fontSize: 10,
                                    color: JetonsShell.navy700))
                            : const Text('sans CR lié',
                                style: TextStyle(
                                    fontSize: 10,
                                    color: JetonsShell.slate400)),
                        if (archiver != null)
                          BoutonIcone(
                              icone: LucideIcons.archive,
                              libelle: 'Archiver le cliché',
                              onPressed: archiver),
                      ]),
                ),
                const SizedBox(height: 4),
                Wrap(spacing: 2, children: [
                  if (octets != null)
                    BoutonIcone(key: Key('img:cliche:voir:${r['id']}'), icone: LucideIcons.maximize2, libelle: 'Agrandir (zoom, contraste)', onPressed: () => ouvrirVisionneuse(context, r)),
                  BoutonIcone(
                      key: Key('img:cliche:comparer:${r['id']}'),
                      icone: choisi ? LucideIcons.squareCheck : LucideIcons.columns2,
                      libelle: choisi ? 'Retirer de la comparaison' : 'Choisir pour comparer',
                      onPressed: basculerComparaison),
                  if (octets != null)
                    BoutonIcone(key: Key('img:cliche:telecharger:${r['id']}'), icone: LucideIcons.download, libelle: 'Télécharger l’image', onPressed: () => telechargerCliche(context, r)),
                  BoutonIcone(
                      key: Key('img:cliche:archive:${r['id']}'), icone: LucideIcons.folderArchive, libelle: 'Télécharger l’archive de l’examen', onPressed: () => telechargerArchiveExamen(context, r)),
                  // Le compte rendu lié s'ouvre ; ABSENT quand le cliché n'en a pas.
                  if (cr != null)
                    BoutonIcone(key: Key('img:cliche:cr:${r['id']}'), icone: LucideIcons.fileText, libelle: 'Ouvrir le compte rendu', onPressed: () => consulterCR(context, cr!)),
                ]),
              ]),
        ),
      ]),
    );
  }
}

/// « Ajouter un cliché » : depuis la galerie, ou DEPUIS LE TABLEAU d'une modalité (Direction, 06/12/2026) — le patient, l'examen, le compte rendu et la demande y sont repris.
void ajouterCliche(BuildContext ctx, ContexteEcran c, {Map<String, Object?> initial = const {}}) => afficherModale<void>(ctx,
    titre: 'Ajouter un cliché',
    taille: TailleModale.lg,
    corps: _ModaleCliche(contexte: c, ecran: ctx, initial: initial),
    pied: null);

class _ModaleCliche extends StatefulWidget {
  const _ModaleCliche({required this.contexte, required this.ecran, this.initial = const {}});
  final ContexteEcran contexte;

  /// Le contexte de l'ÉCRAN : une modale vit au-dessus de la coque, hors du `ContexteEcran`.
  final BuildContext ecran;

  /// Ce que l'écran appelant connaît déjà (`patientCode`, `crReference`, `examen`, `demandeImagerieId`).
  final Map<String, Object?> initial;
  @override
  State<_ModaleCliche> createState() => _EtatModaleCliche();
}

class _EtatModaleCliche extends State<_ModaleCliche> {
  late final ControleurFormulaire _f;
  final _chemin = TextEditingController();
  String? _fichier;
  String? _avertissement;
  Uint8List? _apercu;

  @override
  void initState() {
    super.initState();
    final m = widget.contexte.magasin;
    _f = ControleurFormulaire([
      ChampDef(
          nom: 'patientCode',
          libelle: 'Patient',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.demi,
          options: optionsPatientsImagerie(m)),
      ChampDef(
          nom: 'crReference',
          libelle: 'Compte rendu lié',
          type: TypeChamp.select,
          col: ColChamp.demi,
          options: [
            const OptionChamp('', '— aucun —'),
            for (final r in m.collection('resultatsImagerie').actives)
              OptionChamp('${r['reference']}',
                  '${r['reference']} — ${r['examen']} — ${r['patient']}')
          ]),
      ChampDef(
          nom: 'examen',
          libelle: 'Examen',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.demi,
          options: [
            for (final x in catalogueExamens(m))
              OptionChamp('${x['label']}', '${x['label']}')
          ]),
      const ChampDef(
          nom: 'legende',
          libelle: 'Légende',
          col: ColChamp.demi),
    ], {
      for (final k in const ['patientCode', 'crReference', 'examen'])
        if (_vrai(widget.initial[k])) k: '${widget.initial[k]}'
    });
  }

  @override
  void dispose() {
    _f.dispose();
    _chemin.dispose();
    super.dispose();
  }

  /// Lit l'image choisie : PNG, JPEG ou WEBP ; au-delà de deux mégaoctets, la conservation locale sature vite — on le DIT.
  Future<void> _charger() async {
    final chemin = _chemin.text.trim();
    setState(() {
      _fichier = null;
      _apercu = null;
      _avertissement = null;
    });
    if (chemin.isEmpty) return;
    final ext = chemin.split('.').last.toLowerCase();
    final type = _typesImage[ext];
    final f = File(chemin);
    if (type == null || !f.existsSync()) {
      ToastsSigh.afficher(
          widget.ecran,
          type == null
              ? 'Format non reconnu : PNG, JPEG ou WEBP.'
              : 'Fichier introuvable.',
          type: TypeToast.erreur);
      return;
    }
    // Lecture synchrone : une image de cliché pèse quelques centaines de Ko, et l'interface ne doit pas se repeindre à mi-chemin.
    final octets = f.readAsBytesSync();
    if (!mounted) return;
    setState(() {
      if (octets.length > 2 * 1024 * 1024) {
        _avertissement =
            'Fichier de ${(octets.length / 1024).round()} Ko — au-delà de deux mégaoctets, le stockage local sature vite. Exporter le cliché en résolution plus basse.';
      }
      _fichier = 'data:$type;base64,${base64Encode(octets)}';
      _apercu = octets;
    });
  }

  void _conserver() {
    final c = widget.contexte;
    final v = _f.valider();
    if (v == null) {
      ToastsSigh.afficher(widget.ecran, 'Le formulaire comporte des erreurs.',
          type: TypeToast.erreur);
      return;
    }
    if (_fichier == null) {
      ToastsSigh.afficher(widget.ecran, 'Choisir une image.',
          type: TypeToast.erreur,
          detail: 'Un cliché sans image n’est qu’une légende.');
      return;
    }
    final pt = c.magasin
        .collection('patients')
        .actives
        .where((x) => x['code'] == v['patientCode'])
        .firstOrNull;
    c.magasin.collection('clichesImagerie').inserer({
      'date': c.aujourdhui.toIso8601String(),
      'patientId': pt?['id'],
      'patient': pt != null ? '${pt['nom']} ${pt['prenom']}' : v['patientCode'],
      'patientCode': v['patientCode'],
      'examen': v['examen'],
      'legende': _vrai(v['legende']) ? v['legende'] : '',
      'crReference': _vrai(v['crReference']) ? v['crReference'] : null,
      // La demande d'origine (import depuis le tableau ou la file) : c'est elle qui passe « clichés acquis » au poste.
      if (_vrai(widget.initial['demandeImagerieId'])) 'demandeImagerieId': widget.initial['demandeImagerieId'],
      'fichier': _fichier,
      'deposePar': acteur(c).nom,
      'statut': 'actif',
    }, prefixe: 'CLI');
    Navigator.of(context).pop();
    ToastsSigh.afficher(widget.ecran, 'Cliché conservé.', type: TypeToast.succes);
  }

  @override
  Widget build(BuildContext context) =>
      Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FormulaireSigh(controleur: _f),
        const SizedBox(height: 12),
        const LibelleChamp('Image * — PNG, JPEG ou WEBP'),
        Row(children: [
          Expanded(
              child: TextField(
                  key: const Key('img:chemin'),
                  controller: _chemin,
                  style: styleSaisie,
                  decoration: decorationChamp(
                      indicatif: 'Chemin du fichier image sur ce poste'),
                  onSubmitted: (_) => _charger())),
          const SizedBox(width: 8),
          BoutonSigh(
              libelle: 'Charger',
              icone: LucideIcons.imagePlus,
              variante: VarianteBouton.secondaire,
              onPressed: _charger),
        ]),
        if (_avertissement != null) ...[
          const SizedBox(height: 8),
          NoteSigh(_avertissement!,
              ton: TonSigh.attention, icone: LucideIcons.triangleAlert),
        ],
        if (_apercu != null)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 160),
                      child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(_apercu!,
                              fit: BoxFit.contain,
                              semanticLabel: 'Aperçu du cliché',
                              errorBuilder: (_, __, ___) =>
                                  const SizedBox()))))),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          BoutonSigh(
              libelle: 'Annuler',
              variante: VarianteBouton.secondaire,
              onPressed: () => Navigator.of(context).pop()),
          const SizedBox(width: 8),
          BoutonSigh(
              libelle: 'Conserver le cliché',
              icone: LucideIcons.imagePlus,
              onPressed: _conserver),
        ]),
      ]);
}
