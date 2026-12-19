import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m8/commun.dart' show dateDe;
import '../m9/commun.dart' show monoTexte, pieceM9;
import '../m14/soignants.dart' show intervenantsConsolides, ligneIntervenant;
import '../../documents/panneau_scan.dart' show SelecteursScan;
import '../../impression/apercu.dart' show afficherApercu;
import '../../impression/piece.dart';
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
        // LA LISTE CONSOLIDÉE (Direction, 06/12/2026) : le personnel soignant RH, les soignants habilités et les intervenants externes, sans doublon (la même lecture que
        // « Prescripteurs & exécutants »), puis les fiches de soignant archivées, lisibles ici.
        final tous = [
          ...intervenantsConsolides(c.magasin),
          for (final s in c.magasin.collection('soignants').archivees) ligneIntervenant(c.magasin, s),
        ];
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
        {...s, 'matricule': _matricule(c.magasin, s), 'qualiteLibelle': _libelleQualite(s), 'secteursTexte': secSecteursEnTexte(s['secteurs'], specialites: c.magasin.collection('specialites').toutes)}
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
            options: [for (final s in secSecteursExercice(c.magasin.collection('specialites').actives)) OptionChamp('${s['code']}', '${s['label']}')],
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
                            // IDENTITÉ PROFESSIONNELLE (Direction, 06/12/2026) : origine, spécialité, N° d'inscription à l'Ordre, rôle clinique — une ligne, jamais une valeur supposée.
                            Text(
                              key: const Key('fiche-soignant-identite'),
                              [
                                paiLibelleOrigine(paiOrigineIntervenant(x)),
                                if (texteFiche(x['specialite'], '').isNotEmpty) texteFiche(x['specialite']),
                                'N° Ordre : ${numeroOrdreDe([x], id: x['id']) ?? 'non renseigné'}',
                                paiLibelleRoleClinique(paiRoleClinique(x)),
                                if (paiOrigineIntervenant(x) == paiOrigineExterne && texteFiche(x['structure'], '').isNotEmpty) texteFiche(x['structure']),
                              ].join(' · '),
                              style: const TextStyle(color: JetonsShell.slate500, fontSize: 12),
                            ),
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
                  BoutonSigh(
                    key: const Key('fiche-soignant-imprimer'),
                    libelle: 'Imprimer la fiche',
                    icone: LucideIcons.printer,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => afficherApercu(context, pieceFicheSoignant(c, x, ordonnances: ordonnances.length, analyses: demandes.length)),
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
            OngletDef(
              id: 'signature',
              libelle: 'Signature et cachet',
              construire: (_) => _SignatureCachet(c: c, x: x),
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
      ligne('Valider le laboratoire', 'Valider les résultats d’analyses', x['valideLabo']),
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
            for (final s in codes) {'code': s, 'libelle': secLibelleSecteurSoins(s, specialites: c.magasin.collection('specialites').toutes)},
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

/// LA FICHE IMPRIMÉE d'un prescripteur / exécutant : identité, N° d'Ordre, habilitations, activité. Aucune valeur supposée : ce qui manque s'imprime « Non renseigné ».
PieceA4 pieceFicheSoignant(ContexteEcran c, Fiche x, {required int ordonnances, required int analyses}) {
  String oui(Object? v) => secVrai(v) ? 'Oui' : 'Non';
  return pieceM9(c,
      titre: 'Fiche prescripteur / exécutant',
      sousTitre: '${x['nomComplet']}',
      cartouche: [
        ('Nom et prénoms', '${x['nomComplet']}'),
        ('Qualité', texteFiche(secQualite(x['qualite'] ?? x['fonction'])?['label'] ?? x['qualite'] ?? x['fonction'])),
        ('Spécialité', texteFiche(x['specialite'], 'Non renseignée')),
        ('N° d’inscription à l’Ordre', numeroOrdreDe([x], id: x['id']) ?? 'Non renseigné'),
        ('Origine', paiLibelleOrigine(paiOrigineIntervenant(x))),
        ('Matricule', texteFiche(x['matricule'])),
      ],
      blocs: [
        BlocTableau(TableauEtat(colonnes: [
          ColonneEtat(libelle: 'Habilitation', valeur: (r) => r['k']),
          ColonneEtat(libelle: 'Accordée', valeur: (r) => r['v']),
        ], lignes: [
          for (final (champ, libelle) in paiHabilitations) {'k': libelle, 'v': oui(x[champ])},
          {'k': 'Superviser les soins', 'v': oui(x['supervise'])},
        ])),
        BlocTexte('Activité enregistrée : $ordonnances ordonnance(s) signée(s), $analyses analyse(s) prescrite(s).'),
      ],
      signatures: [Signature('Le Praticien', nom: '${x['nomComplet']}', mention: 'Signature et cachet'), const Signature('La Direction')]);
}

/// La taille maximale d'une signature ou d'un cachet numérisé, en octets : une image légère (elle voyage avec la fiche).
const int _tailleMaxSignature = 300 * 1024;

/// « Signature et cachet » : l'image numérisée (PNG ou JPEG) déposée par le sélecteur de NUMÉRISATION existant ; elle se garde sur la fiche de soignant. Un agent RH sans fiche de
/// soignant reçoit d'abord ses habilitations (écran « Prescripteurs & exécutants »).
class _SignatureCachet extends StatefulWidget {
  const _SignatureCachet({required this.c, required this.x});
  final ContexteEcran c;
  final Fiche x;
  @override
  State<_SignatureCachet> createState() => _EtatSignatureCachet();
}

class _EtatSignatureCachet extends State<_SignatureCachet> {
  Future<void> _deposer(String champ) async {
    final c = widget.c;
    final f = await SelecteursScan.choisir(docFamillePatient);
    if (f == null || !mounted) return;
    final nom = f.nom.toLowerCase();
    if (!(nom.endsWith('.png') || nom.endsWith('.jpg') || nom.endsWith('.jpeg'))) {
      ToastsSigh.afficher(context, 'Fichier refusé.', type: TypeToast.erreur, detail: 'SIGNATURE_FORMAT : une signature ou un cachet se dépose en image PNG ou JPEG.');
      return;
    }
    if (f.octets.length > _tailleMaxSignature) {
      ToastsSigh.afficher(context, 'Fichier refusé.', type: TypeToast.erreur, detail: 'SIGNATURE_TROP_LOURDE : l’image dépasse 300 Ko ; la numériser en plus basse résolution.');
      return;
    }
    final annuler = c.magasin.collection('soignants').mettreAJour(widget.x['id'], {champ: base64Encode(f.octets), '${champ}Nom': f.nom});
    c.magasin.journaliser(champ == 'signatureImage' ? 'Signature numérisée déposée' : 'Cachet numérisé déposé', 'M14', 'soignant', '${widget.x['id']}', null, {'fichier': f.nom});
    ToastsSigh.afficher(context, 'Image enregistrée.', type: TypeToast.succes, annuler: annuler);
  }

  Widget _image(String champ, String titre) {
    final v = '${widget.x[champ] ?? ''}';
    Widget apercu;
    try {
      apercu = v.isEmpty ? const Text('Aucune image déposée.') : Image.memory(base64Decode(v), height: 96, fit: BoxFit.contain);
    } catch (_) {
      apercu = const Text('Image illisible : la déposer à nouveau.');
    }
    final peut = widget.c.droit.editer && widget.x['origine'] != 'personnel' && widget.x['aFiche'] != false;
    return CarteSigh(
        titre: titre,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          apercu,
          if (peut) ...[
            const SizedBox(height: 8),
            BoutonSigh(
                key: Key('fiche-soignant-deposer-$champ'),
                libelle: v.isEmpty ? 'Déposer l’image' : 'Remplacer l’image',
                icone: LucideIcons.upload,
                variante: VarianteBouton.secondaire,
                onPressed: () => _deposer(champ)),
          ],
        ]));
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.x['origine'] == 'personnel')
          const NoteSigh('Cet agent n’a pas encore de fiche de soignant : régler d’abord ses habilitations (« Prescripteurs & exécutants »), puis déposer sa signature.',
              ton: TonSigh.info),
        _image('signatureImage', 'Signature numérisée'),
        const SizedBox(height: 12),
        _image('cachetImage', 'Cachet numérisé'),
      ]);
}
