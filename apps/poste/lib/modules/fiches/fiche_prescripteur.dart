import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m8/commun.dart' show dateDe;
import '../m9/commun.dart' show monoTexte;
import 'blocs_fiche.dart';
import 'ecran_fiche.dart';

/// « Fiche prescripteur / exécutant » (Direction, 24/11/2026, image 150) : l'écran n'affichait qu'un état vide tant qu'aucun soignant n'était choisi. Deux états :
///  * SANS sélection : un sélecteur de soignants (recherche par nom, matricule, fonction ou secteur ; filtres par fonction, secteur et statut), ou, quand il n'y en a aucun, un état vide qui dit
///    d'où viennent les soignants et offre les commandes que le rôle détient (personnel, déclaration, import : absentes sans le droit) ;
///  * AVEC sélection : l'en-tête du soignant (avatar, nom, fonction, matricule, statut, commandes), trois indicateurs lus du magasin, puis les onglets Habilitations, Secteurs, Ordonnances, Analyses
///    prescrites et Journal (ce dernier absent sans le droit du journal).
/// Lecture seule : les habilitations se modifient dans « Prescripteurs & exécutants de soins » (RG-14 : un soignant s'y archive, il ne se supprime jamais ; un archivé reste lisible ici).
class EcranFichePrescripteur extends StatefulWidget with EcranMaquette {
  const EcranFichePrescripteur(this.def, {super.key});
  final DefFiche def;

  @override
  String get titre => def.titre;
  @override
  String get description => def.description;

  @override
  State<EcranFichePrescripteur> createState() => _EtatFichePrescripteur();
}

class _EtatFichePrescripteur extends State<EcranFichePrescripteur> {
  VoidCallback? _desabonner;
  String? _id;

  @override
  void initState() {
    super.initState();
    final d = widget.def;
    _id = CiblesFiches.prendre(d.type, ecran: d.ecran);
    _desabonner = CiblesFiches.abonner(d.type, (id) {
      if (mounted) setState(() => _id = id);
    }, ecran: d.ecran);
  }

  @override
  void dispose() {
    _desabonner?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final d = widget.def;
    return ListenableBuilder(
      listenable: Listenable.merge([
        for (final n in [...d.collections, 'personnel']) c.magasin.collection(n),
      ]),
      builder: (context, _) {
        final tous = d.elements(c);
        final choisi = tous.where((f) => '${f['id']}' == _id).firstOrNull;
        if (choisi == null)
          return _Selecteur(
            c: c,
            soignants: tous,
            alChoisir: (id) => setState(() => _id = id),
          );
        return KeyedSubtree(
          key: ValueKey('fiche-soignant:${choisi['id']}'),
          child: _FicheSoignant(
            c: c,
            x: choisi,
            alChanger: () => setState(() => _id = null),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Aides
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les initiales (deux premiers mots) d'un nom.
String _initiales(String nom) => nom.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0]).join().toUpperCase();

/// Le matricule du soignant : celui de son dossier du personnel (`personnelId`), jamais ressaisi.
String _matricule(Magasin m, Fiche x) {
  final id = x['personnelId'];
  if (id == null) return '—';
  final a = m.collection('personnel').toutes.where((p) => '${p['id']}' == '$id').firstOrNull;
  final v = a?['matricule'] ?? id;
  return texteFiche(v);
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.nom, {this.taille = 32});
  final String nom;
  final double taille;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: taille,
          height: taille,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: JetonsShell.navy100,
            shape: BoxShape.circle,
          ),
          child: Text(
            _initiales(nom),
            style: TextStyle(
              color: JetonsShell.navy800,
              fontSize: taille >= 48 ? 18 : 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
}

String _libelleQualite(Fiche x) => '${secQualite(x['qualite'])?['label'] ?? texteFiche(x['qualite'])}';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Sans sélection : le sélecteur
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _Selecteur extends StatelessWidget {
  const _Selecteur({required this.c, required this.soignants, required this.alChoisir});
  final ContexteEcran c;
  final List<Fiche> soignants;
  final void Function(String id) alChoisir;

  @override
  Widget build(BuildContext context) {
    bool ouvre(String e) => c.ouvre?.call(e) ?? true;
    final k = secCompteSoignants(soignants.where((s) => s['statut'] != 'archive').toList());
    final lignes = <Fiche>[
      for (final s in soignants)
        {...s, 'matricule': _matricule(c.magasin, s), 'qualiteLibelle': _libelleQualite(s), 'secteursTexte': secSecteursEnTexte(s['secteurs'])}
    ];
    Widget badge(String t, TonSigh ton) => BadgeSigh(t, ton: ton);
    return FicheSansSelectionSigh(
      titre: 'Choisir un soignant',
      lignes: lignes,
      alChoisir: alChoisir,
      nomExport: 'soignants',
      libelleRecherche: 'Rechercher par nom, matricule, fonction ou secteur…',
      triInitial: 'nomComplet',
      kpis: [
        KpiSigh(libelle: 'Soignants', valeur: nombre(k.total), icone: LucideIcons.usersRound, ton: TonSigh.navy),
        KpiSigh(libelle: 'Prescripteurs', valeur: nombre(k.prescripteurs), icone: LucideIcons.clipboardPlus, ton: TonSigh.info),
        KpiSigh(libelle: 'Exécutants de soins', valeur: nombre(k.executants), icone: LucideIcons.syringe, ton: TonSigh.succes),
      ],
      videMessage: 'Aucun prescripteur ni exécutant de soins enregistré.',
      videIndice: 'Les soignants viennent des fiches du personnel (ruban RH) : ouvrez la fiche d’un agent, puis déclarez-le comme prescripteur ou exécutant de soins.',
      videIcone: LucideIcons.userRoundCog,
      videActions: [
        if (ouvre('m10-personnel')) BoutonSigh(key: const Key('fiche-soignant-vide-personnel'), libelle: 'Ouvrir le personnel', icone: LucideIcons.users, onPressed: () => c.aller('m10-personnel')),
        if (ouvre('m14-soignants'))
          BoutonSigh(key: const Key('fiche-soignant-vide-declarer'), libelle: 'Déclarer un soignant', icone: LucideIcons.userRoundCog, variante: VarianteBouton.secondaire, onPressed: () => c.aller('m14-soignants')),
        ...actionsImporter(context, 'personnel'),
      ],
      filtres: [
        FiltreTableau(nom: 'qualite', libelle: 'Fonction', options: [for (final q in secQualitesSoignant) OptionChamp('${q['code']}', '${q['label']}')]),
        FiltreTableau(
            nom: 'secteurs',
            libelle: 'Secteur',
            options: [for (final s in secSecteursSoins) OptionChamp('${s['code']}', '${s['label']}')],
            correspond: (r, v) => ((r['secteurs'] as List?) ?? const []).map((e) => '$e').contains(v)),
        FiltreTableau(nom: 'statut', libelle: 'Statut', options: const [OptionChamp('actif', 'Actif'), OptionChamp('archive', 'Archivé')], correspond: (r, v) => (r['statut'] == 'archive') == (v == 'archive')),
      ],
      colonnes: [
        ColonneTableau(
            cle: 'nomComplet',
            libelle: 'Soignant',
            texte: (r) => '${r['nomComplet']}',
            rendu: (_, r) => Row(mainAxisSize: MainAxisSize.min, children: [
                  _Avatar('${r['nomComplet']}'),
                  const SizedBox(width: 10),
                  Flexible(child: Text('${r['nomComplet']}', style: const TextStyle(fontWeight: FontWeight.w600, color: JetonsShell.slate900), overflow: TextOverflow.ellipsis)),
                ])),
        ColonneTableau(cle: 'matricule', libelle: 'Matricule', texte: (r) => '${r['matricule']}', rendu: (_, r) => monoTexte(r['matricule'])),
        ColonneTableau(cle: 'poste', libelle: 'Fonction', texte: (r) => texteFiche(r['poste'])),
        ColonneTableau(cle: 'qualiteLibelle', libelle: 'Qualité', texte: (r) => '${r['qualiteLibelle']}'),
        ColonneTableau(
            cle: 'role',
            libelle: 'Rôle de soin',
            triable: false,
            texte: (r) => [if (secVrai(r['prescrit'])) 'Prescrit', if (secVrai(r['execute'])) 'Exécute', if (secVrai(r['supervise'])) 'Supervise'].join(' · '),
            rendu: (_, r) => Wrap(spacing: 4, runSpacing: 4, children: [
                  if (secVrai(r['prescrit'])) badge('Prescrit', TonSigh.info),
                  if (secVrai(r['execute'])) badge('Exécute', TonSigh.succes),
                  if (secVrai(r['supervise'])) badge('Supervise', TonSigh.neutre),
                ])),
        ColonneTableau(cle: 'secteursTexte', libelle: 'Secteurs', texte: (r) => '${r['secteursTexte']}'),
        ColonneTableau(cle: 'statut', libelle: 'Statut', texte: (r) => r['statut'] == 'archive' ? 'Archivé' : 'Actif', rendu: (_, r) => statutBadge(r['statut'] == 'archive' ? 'archive' : 'actif')),
      ],
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Avec sélection : la fiche
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _FicheSoignant extends StatelessWidget {
  const _FicheSoignant({required this.c, required this.x, this.alChanger});
  final ContexteEcran c;
  final Fiche x;
  final VoidCallback? alChanger;

  bool _ouvre(String e) => c.ouvre?.call(e) ?? true;

  @override
  Widget build(BuildContext context) {
    final nom = '${x['nomComplet']}';
    final cles = {
      for (final r in [x['id'], x['nomComplet']])
        if (r != null && '$r'.isNotEmpty) '$r',
    };
    final ordonnances = trierPar<Fiche>(
      [
        for (final o in c.magasin.collection('ordonnances').actives)
          if ('${o['medecin']}' == nom) o,
      ],
      (o) => o['date'],
      descendant: true,
    );
    final demandes = trierPar<Fiche>(
      [
        for (final d in c.magasin.collection('demandesAnalyses').actives)
          if ('${d['prescripteur']}' == nom) d,
      ],
      (d) => d['dateHeure'],
      descendant: true,
    );
    final voitJournal = _ouvre('m14-audit');
    final journal = voitJournal
        ? trierPar<Fiche>(
            [
              for (final a in c.magasin.collection('audit').toutes)
                if (cles.contains('${a['reference']}')) a,
            ],
            (a) => a['dateHeure'],
            descendant: true,
          )
        : <Fiche>[];
    final secteurs = [
      for (final s in ((x['secteurs'] as List?) ?? const [])) '$s',
    ];
    final archive = x['statut'] == 'archive';

    // La dernière activité : la date la plus récente parmi les ordonnances, les analyses prescrites et (si le rôle voit le journal) les entrées du journal.
    final dates = [
      for (final o in ordonnances) '${o['date'] ?? ''}',
      for (final d in demandes) '${d['dateHeure'] ?? ''}',
      for (final a in journal) '${a['dateHeure'] ?? ''}',
    ].where((s) => s.length >= 10).map((s) => s.substring(0, 10)).toList()
      ..sort();
    final derniere = dates.isEmpty ? '—' : dateDe(dates.last);

    final qualite = _libelleQualite(x);
    final poste = texteFiche(x['poste'], '');
    final fonction = [
      if (poste.isNotEmpty) poste,
      if (qualite != '—' && qualite != poste) qualite,
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CarteSigh(
          child: Column(
            key: const Key('fiche-soignant-entete'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _Avatar(nom, taille: 56),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nom,
                          style: const TextStyle(
                            color: JetonsShell.slate900,
                            fontSize: 20,
                            height: 28 / 20,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          fonction.isEmpty ? '—' : fonction,
                          style: const TextStyle(
                            color: JetonsShell.slate600,
                            fontSize: 14,
                            height: 20 / 14,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Matricule ',
                                  style: TextStyle(
                                    color: JetonsShell.slate500,
                                    fontSize: 12,
                                  ),
                                ),
                                monoTexte(_matricule(c.magasin, x)),
                              ],
                            ),
                            statutBadge(archive ? 'archive' : 'actif'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (alChanger != null)
                    BoutonSigh(
                      key: const Key('fiche-soignant-changer'),
                      libelle: 'Changer de soignant',
                      icone: LucideIcons.arrowLeftRight,
                      variante: VarianteBouton.secondaire,
                      onPressed: alChanger,
                    ),
                  if (x['personnelId'] != null && _ouvre('m10-employe-profil'))
                    BoutonSigh(
                      libelle: 'Fiche de l’agent',
                      icone: LucideIcons.idCard,
                      variante: VarianteBouton.secondaire,
                      onPressed: () => ouvrirFiche(
                        c,
                        TypeFiche.agent,
                        x['personnelId'],
                        'm10-employe-profil',
                      ),
                    ),
                  if (_ouvre('m14-soignants'))
                    BoutonSigh(
                      libelle: 'Modifier les habilitations',
                      icone: LucideIcons.userRoundCog,
                      variante: VarianteBouton.secondaire,
                      onPressed: () => c.aller('m14-soignants'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        KpiGrilleSigh(
          kpis: [
            KpiSigh(
              libelle: 'Ordonnances',
              valeur: nombre(ordonnances.length),
              icone: LucideIcons.clipboardList,
              ton: TonSigh.info,
            ),
            KpiSigh(
              libelle: 'Analyses prescrites',
              valeur: nombre(demandes.length),
              icone: LucideIcons.flaskConical,
              ton: TonSigh.succes,
            ),
            KpiSigh(
              libelle: 'Dernière activité',
              valeur: derniere,
              icone: LucideIcons.clock,
              ton: TonSigh.neutre,
            ),
          ],
        ),
        const SizedBox(height: 16),
        OngletsSigh(
          onglets: [
            OngletDef(
              id: 'habilitations',
              libelle: 'Habilitations',
              construire: (_) => _habilitations(),
            ),
            OngletDef(
              id: 'secteurs',
              libelle: 'Secteurs',
              compte: secteurs.length,
              construire: (_) => _secteurs(secteurs),
            ),
            OngletDef(
              id: 'ordonnances',
              libelle: 'Ordonnances',
              compte: ordonnances.length,
              construire: (_) => _ordonnances(ordonnances),
            ),
            OngletDef(
              id: 'analyses',
              libelle: 'Analyses prescrites',
              compte: demandes.length,
              construire: (_) => _analyses(demandes),
            ),
            if (voitJournal)
              OngletDef(
                id: 'journal',
                libelle: 'Journal',
                compte: journal.length,
                construire: (_) => _journal(journal),
              ),
          ],
        ),
      ],
    );
  }

  Widget _tableau(Widget t) => CarteSigh(sansRemplissage: true, child: t);

  Widget _habilitations() {
    Fiche ligne(String l, String detail, Object? v) => {
          'habilitation': l,
          'detail': detail,
          'v': secVrai(v),
        };
    final lignes = [
      ligne(
        'Prescrire',
        'Signer des ordonnances et prescrire des analyses',
        x['prescrit'],
      ),
      ligne(
        'Exécuter les soins',
        'Réaliser et enregistrer les soins prescrits',
        x['execute'],
      ),
      ligne('Superviser les soins', 'Superviser sans exécuter', x['supervise']),
      ligne(
        'Réaliser l’imagerie',
        'Réaliser des examens d’imagerie',
        x['realiseImagerie'],
      ),
    ];
    return _tableau(
      MiniTableauSigh(
        colonnes: [
          ColonneMini('Habilitation', (l) => '${l['habilitation']}'),
          ColonneMini('Portée', (l) => '${l['detail']}'),
          ColonneMini(
            'Accordée',
            (l) => l['v'] == true ? 'Oui' : 'Non',
            rendu: (l) => BadgeSigh(
              l['v'] == true ? 'Oui' : 'Non',
              ton: l['v'] == true ? TonSigh.succes : TonSigh.neutre,
            ),
          ),
        ],
        lignes: lignes,
      ),
    );
  }

  Widget _secteurs(List<String> codes) => _tableau(
        MiniTableauSigh(
          colonnes: [
            ColonneMini('Secteur', (l) => '${l['libelle']}'),
            ColonneMini(
              'Code',
              (l) => '${l['code']}',
              rendu: (l) => monoTexte(l['code']),
            ),
          ],
          lignes: [
            for (final s in codes) {'code': s, 'libelle': secLibelleSecteurSoins(s)},
          ],
          vide: 'Aucun secteur affecté à ce soignant.',
        ),
      );

  Widget _ordonnances(List<Fiche> l) => _tableau(
        MiniTableauSigh(
          colonnes: [
            ColonneMini(
              'N°',
              (o) => texteFiche(o['numero']),
              rendu: (o) => monoTexte(o['numero']),
            ),
            ColonneMini('Date', (o) => dateDe(o['date'])),
            ColonneMini('Patient', (o) => texteFiche(o['patient'])),
          ],
          lignes: l.take(25).toList(),
          vide: 'Aucune ordonnance signée par ce soignant.',
        ),
      );

  Widget _analyses(List<Fiche> l) => _tableau(
        MiniTableauSigh(
          colonnes: [
            ColonneMini('Référence', (d) => texteFiche(d['reference'])),
            ColonneMini('Analyse', (d) => texteFiche(d['analyse'])),
            ColonneMini('Patient', (d) => texteFiche(d['patient'])),
            ColonneMini(
              'État',
              (d) => '',
              rendu: (d) => statutBadge(d['etatAnalyse']),
            ),
          ],
          lignes: l.take(25).toList(),
          vide: 'Aucune analyse prescrite par ce soignant.',
        ),
      );

  Widget _journal(List<Fiche> l) => _tableau(
        MiniTableauSigh(
          colonnes: [
            ColonneMini('Date', (a) => dateHeureFiche(a['dateHeure'])),
            ColonneMini('Action', (a) => texteFiche(a['action'])),
            ColonneMini('Par', (a) => texteFiche(a['utilisateur'])),
            ColonneMini('Module', (a) => texteFiche(a['module'])),
          ],
          lignes: l.take(30).toList(),
          vide: 'Aucune entrée du journal pour ce soignant.',
        ),
      );
}

/// Le corps de la fiche d'un soignant déjà choisi (la définition [defPrescripteurFiche] le déclare) : sans la commande « Changer de soignant », qui n'a de sens que dans l'écran.
Widget corpsPrescripteur(BuildContext ctx, ContexteEcran c, Fiche x) => _FicheSoignant(c: c, x: x);
