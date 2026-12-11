import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import '../../core/service_parametres.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'rap_commun.dart';
import 'rap_modeles_ui.dart';
import 'rap_requetes.dart';

/// `rapports-generateur` — « Générateur de rapports » : la composition d'un rapport personnalisé — périmètre, période, sections d'indicateurs et mise en
/// forme — puis prévisualisation et impression sur le papier à en-tête officiel. Quatre modèles enregistrés préchargent le formulaire.
///
/// Les indicateurs sont CALCULÉS depuis les registres du poste (`rapDonneesSection`), jamais saisis. L'écran PRODUIT une pièce : il est fermé aux rôles
/// qui n'écrivent pas (vague 67). Un refus se nomme : aucune section cochée, formulaire invalide.
class EcranRapGenerateur extends StatelessWidget with EcranMaquette {
  const EcranRapGenerateur({super.key});

  @override
  String get titre => 'Générateur de rapports';

  @override
  String get description =>
      'Composition d’un rapport personnalisé : périmètre, période, indicateurs et mise en forme.';

  @override
  Widget build(BuildContext context) => const _VueGenerateur();
}

class _VueGenerateur extends StatefulWidget {
  const _VueGenerateur();
  @override
  State<_VueGenerateur> createState() => _VueGenerateurState();
}

class _VueGenerateurState extends State<_VueGenerateur> {
  ControleurFormulaire? _f;
  final Map<String, bool> _coche = {
    for (final s in rapSections) s.id: s.id == 'activite' || s.id == 'financier'
  };

  /// LA COPIE FIGÉE du modèle chargé (code, version, textes riches) : le rapport généré garde le texte du modèle TEL QU'IL ÉTAIT au chargement, quoi qu'il devienne ensuite.
  Map<String, Object?>? _copie;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = ContexteEcran.of(context);
    // La date de début est celle de la maquette (1ᵉʳ août 2026, écrite en dur dans `rapports.js`) : portée fidèlement, signalée (E1043).
    _f ??= ControleurFormulaire([
      const ChampDef(
          nom: 'titre',
          libelle: 'Titre du rapport',
          requis: true,
          col: ColChamp.plein),
      const ChampDef(
          nom: 'sousTitre', libelle: 'Sous-titre', col: ColChamp.plein),
      ChampDef(
          nom: 'destinataire',
          libelle: 'Destinataire',
          type: TypeChamp.select,
          options: [
            const OptionChamp('', '—'),
            for (final d in rapDestinataires) OptionChamp(d)
          ]),
      ChampDef(
          nom: 'periode',
          libelle: 'Période',
          type: TypeChamp.select,
          requis: true,
          options: [for (final p in rapPeriodesRapport) OptionChamp(p)]),
      const ChampDef(nom: 'dateDebut', libelle: 'Du', type: TypeChamp.date),
      const ChampDef(nom: 'dateFin', libelle: 'Au', type: TypeChamp.date),
      ChampDef(
          nom: 'filigrane',
          libelle: 'Filigrane',
          type: TypeChamp.select,
          options: [
            const OptionChamp('', '—'),
            for (final f in rapFiligranes) OptionChamp(f)
          ]),
    ], {
      'titre': 'Rapport d’activité',
      'sousTitre': 'Période : ${moisAnnee(c.aujourdhui)}',
      'periode': 'Mensuelle',
      'dateDebut': '2026-08-01',
      'dateFin': iso(c.aujourdhui),
    });
  }

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  void _charger(BuildContext ctx, RapModeleEdite m) {
    final r = rapChargerModele(RapModele(m.nom, m.destinataire, m.sections));
    _f!.poser('titre', r.titre);
    _f!.poser('destinataire', r.destinataire);
    setState(() {
      _copie = rapModeleCopieFigee(m);
      for (final s in rapSections) {
        _coche[s.id] = r.sections.contains(s.id);
      }
    });
    ToastsSigh.afficher(ctx, 'Modèle « ${m.nom} » chargé.',
        type: TypeToast.info);
  }

  RapSources _sources(Magasin m) => RapSources(
        patients: m.collection('patients').actives,
        consultations: m.collection('consultations').actives,
        admissions: m.collection('admissions').actives,
        factures: m.collection('factures').actives,
        produits: m.collection('produits').actives,
        lots: lotsAvecStatutAJour(m, DateTime.now()),
        personnel: m.collection('personnel').actives,
        ecritures: m.collection('ecritures').actives,
        demandesAnalyses: m.collection('demandesAnalyses').actives,
        // D.ANALYSES et D.ASSUREURS de la maquette sont des référentiels statiques ; au poste ce sont les collections `analyses` et `assureurs`.
        nbAnalyses: m.collection('analyses').actives.length,
        nbAssureurs: m.collection('assureurs').actives.length,
      );

  /// Télécharge le PDF d'un MODÈLE enregistré : le titre, le destinataire et les sections du modèle, la période, les dates et le filigrane du formulaire.
  /// Le formulaire n'est PAS modifié. Le fichier s'écrit à l'emplacement choisi par l'agent ; tout refus se dit à l'écran.
  Future<void> _telechargerModele(BuildContext ctx, ContexteEcran c, RapModeleEdite m) async {
    final piece = _piece(ctx, c, modele: m);
    if (piece == null) return;
    _journaliserCopie(c, piece.titre, rapModeleCopieFigee(m));
    await telechargerPdf(ctx, piece);
  }

  /// La trace de la COPIE FIGÉE (RG-12) : le rapport généré à partir d'un modèle garde, au journal, le texte du modèle tel qu'il était (version, introduction, conclusion).
  void _journaliserCopie(ContexteEcran c, String titre, Map<String, Object?>? copie) {
    if (copie == null) return;
    c.magasin.journaliser('Rapport généré depuis un modèle', 'RAP', 'Rapport', titre, null, copie);
  }

  /// Télécharge le PDF du rapport tel que composé dans le formulaire.
  Future<void> _telechargerRapport(BuildContext ctx, ContexteEcran c) async {
    final piece = _piece(ctx, c);
    if (piece == null) return;
    _journaliserCopie(c, piece.titre, _copie);
    await telechargerPdf(ctx, piece);
  }

  void _generer(BuildContext ctx, ContexteEcran c) {
    final piece = _piece(ctx, c);
    if (piece == null) return;
    _journaliserCopie(c, piece.titre, _copie);
    rapApercu(ctx, piece);
  }

  /// La pièce du rapport (`null` après un refus NOMMÉ, dit à l'écran). Avec [modele] : titre, destinataire et sections du modèle.
  PieceA4? _piece(BuildContext ctx, ContexteEcran c, {RapModeleEdite? modele}) {
    final v = _f!.valider();
    if (v == null) {
      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.',
          type: TypeToast.erreur);
      return null;
    }
    final mc = modele == null ? null : rapChargerModele(RapModele(modele.nom, modele.destinataire, modele.sections));
    // Les textes riches : ceux du modèle téléchargé, sinon la copie figée du modèle chargé dans le formulaire (jamais le modèle vivant).
    final introRiche = modele != null ? modele.introRiche : '${_copie?['introRiche'] ?? ''}';
    final conclusionRiche = modele != null ? modele.conclusionRiche : '${_copie?['conclusionRiche'] ?? ''}';
    final cochees = mc != null
        ? List<String>.of(mc.sections)
        : [
            for (final s in rapSections)
              if (_coche[s.id] == true) s.id
          ];
    final titreRapport = mc?.titre ?? '${v['titre']}';
    final refus =
        rapRefusGeneration(titre: titreRapport, sectionsCochees: cochees);
    if (refus != null) {
      ToastsSigh.afficher(ctx, refus, type: TypeToast.erreur);
      return null;
    }
    final r = rapComposerRapport(
        titre: titreRapport,
        sousTitre: '${v['sousTitre'] ?? ''}',
        destinataire: mc?.destinataire ?? '${v['destinataire'] ?? ''}',
        periode: '${v['periode']}',
        dateDebut: v['dateDebut'],
        dateFin: v['dateFin'],
        filigrane: '${v['filigrane'] ?? ''}',
        sectionsCochees: cochees,
        utilisateur: acteur(c).nom,
        sources: _sources(c.magasin));
    String jour(Object? d) => rapMs(d) == null
        ? ''
        : dateFR(DateTime.fromMillisecondsSinceEpoch(rapMs(d)!, isUtc: true));
    return PieceA4(
          titre: r.titre,
          sousTitre: r.sousTitre,
          filigrane: r.filigrane,
          reference: rapReference(c),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          cartouche: r.cartouche,
          // Les filtres EN FORCE de la page : listes d'abord, puis les dates (`filtresDeLaPage()`).
          filtres: rapFiltresEnForce([
            ('Destinataire', mc?.destinataire ?? '${v['destinataire'] ?? ''}'),
            ('Période *', '${v['periode']}'),
            ('Filigrane', '${v['filigrane'] ?? ''}'),
            ('Du', jour(v['dateDebut'])),
            ('Au', jour(v['dateFin'])),
          ]),
          blocs: [
            if (!texteRicheVide(introRiche)) BlocRiche(texteRicheLignes(introRiche)),
            for (final (intitule, lignes) in r.sections) ...[
              BlocTexte(intitule.toUpperCase(), gras: true),
              BlocTableau(TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Indicateur', valeur: (x) => x['k']),
                ColonneEtat(
                    libelle: 'Valeur', droite: true, valeur: (x) => x['v']),
              ], lignes: [
                for (final (k, val) in lignes) {'k': k, 'v': val}
              ])),
            ],
            if (!texteRicheVide(conclusionRiche)) BlocRiche(texteRicheLignes(conclusionRiche)),
          ],
          signatures: [
            Signature('Le Rédacteur', nom: acteur(c).nom),
            const Signature('La Direction',
                qualite: PaiQualite.daf),
            const Signature('Le Directeur Médical', qualite: PaiQualite.directeurMedical),
          ],
        );
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final principal =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CarteSigh(
          titre: 'Paramètres du rapport',
          child: FormulaireSigh(controleur: _f!)),
      const SizedBox(height: 16),
      CarteSigh(
          titre: 'Sections à inclure',
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, s) in rapSections.indexed)
              Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                  child: InkWell(
                      key: Key('rap:section:${s.id}'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(
                          () => _coche[s.id] = !(_coche[s.id] ?? false)),
                      child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: JetonsShell.slate200)),
                          child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: Checkbox(
                                        value: _coche[s.id] ?? false,
                                        onChanged: (v) => setState(
                                            () => _coche[s.id] = v == true),
                                        activeColor: JetonsShell.navy900,
                                        visualDensity: VisualDensity.compact,
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap)),
                                const SizedBox(width: 10),
                                Expanded(
                                    child: Text(s.libelle,
                                        style: const TextStyle(
                                            color: JetonsShell.slate700,
                                            fontSize: 14,
                                            height: 20 / 14))),
                              ])))),
          ])),
      if (_copie != null && (!texteRicheVide('${_copie!['introRiche']}') || !texteRicheVide('${_copie!['conclusionRiche']}'))) ...[
        const SizedBox(height: 16),
        CarteSigh(
            titre: 'Textes du modèle chargé',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              NoteSigh(
                  'Copie figée du modèle « ${_copie!['modeleNom']} »${(_copie!['modeleVersion'] as int) > 0 ? ' (version ${_copie!['modeleVersion']})' : ''} : le rapport généré garde ce texte, même si le modèle change ensuite.',
                  key: const Key('rap:copie:note')),
              if (!texteRicheVide('${_copie!['introRiche']}')) ...[
                const SizedBox(height: 10),
                const LibelleChamp('Introduction'),
                EditeurTexteRiche(key: const Key('rap:copie:intro'), valeur: '${_copie!['introRiche']}', lectureSeule: true, hauteur: 220, libelle: 'Introduction (copie figée)'),
              ],
              if (!texteRicheVide('${_copie!['conclusionRiche']}')) ...[
                const SizedBox(height: 10),
                const LibelleChamp('Conclusion'),
                EditeurTexteRiche(key: const Key('rap:copie:conclusion'), valeur: '${_copie!['conclusionRiche']}', lectureSeule: true, hauteur: 220, libelle: 'Conclusion (copie figée)'),
              ],
            ])),
      ],
    ]);
    final lateral =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CarteSigh(
          titre: 'Génération',
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            BoutonSigh(
                libelle: 'Prévisualiser et imprimer',
                icone: LucideIcons.printer,
                onPressed: () => _generer(context, c)),
            const SizedBox(height: 8),
            BoutonSigh(
                key: const Key('rap:telecharger'),
                libelle: 'Télécharger le PDF',
                icone: LucideIcons.download,
                variante: VarianteBouton.secondaire,
                onPressed: () => _telechargerRapport(context, c)),
            const SizedBox(height: 8),
            const NoteSigh(
                'Le rapport reprend automatiquement l’entête et le pied de page officiels de la clinique.'),
          ])),
      const SizedBox(height: 16),
      CarteModelesRapports(
          c: c,
          surCharger: (ctx, m) => _charger(ctx, m),
          surTelecharger: (ctx, m) => _telechargerModele(ctx, c, m)),
    ]);
    // Vague 3 (Direction, 06/12/2026) : le générateur de REQUÊTES (source, colonnes, filtres, regroupement, calculs, modèle, exports) sous le rapport rédigé.
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _mise(principal, lateral),
      const SizedBox(height: 16),
      const CarteGenerateurRequetes(),
    ]);
  }

  Widget _mise(Widget principal, Widget lateral) {
    return LayoutBuilder(builder: (context, k) {
      if (k.maxWidth < 1024) {
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [principal, const SizedBox(height: 16), lateral]);
      }
      final u = (k.maxWidth - 32) / 3;
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: u * 2 + 16, child: principal),
        const SizedBox(width: 16),
        SizedBox(width: u, child: lateral),
      ]);
    });
  }
}
