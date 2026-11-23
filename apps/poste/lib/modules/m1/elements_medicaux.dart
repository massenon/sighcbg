import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'commun_m1.dart';

/// Les listes d'attente des deux référentiels médicaux : (liste, clé du paramètre, entrée « absence d'élément » exclue de l'amorçage).
const _listesMedicales = [
  (refListeAllergies, 'listes.m1.allergies', patAucuneAllergie),
  (refListeAntecedents, 'listes.m1.antecedents', patAucunAntecedent),
];

const _libellesListes = {refListeAllergies: 'Allergie', refListeAntecedents: 'Antécédent'};

/// AMORÇAGE (idempotent) : la collection `elementsReference` porte toute la liste d'attente des paramètres, une fiche par valeur, à l'identifiant stable. Rend le nombre de fiches créées.
/// L'écran « Éléments médicaux » le fait à l'ouverture, pour qu'une valeur d'attente puisse être modifiée ou archivée comme les autres ; tant qu'il n'a pas eu lieu, la liste en vigueur
/// est la liste d'attente (rien ne change à l'écran des formulaires).
int amorcerElementsMedicaux(Magasin m) {
  final col = m.collection(colElementsReference);
  var n = 0;
  for (final (liste, cle, aucun) in _listesMedicales) {
    for (final f in refAAmorcer(liste, ListesReference.valeurs(cle), col.toutes, exclure: [aucun])) {
      col.inserer(f, prefixe: 'ELR');
      n++;
    }
  }
  return n;
}

/// ENRICHISSEMENT : les valeurs SAISIES LIBREMENT sur un dossier (allergies, antécédents) qui ne figurent pas dans la liste en vigueur entrent au référentiel (statut actif), pour les saisies
/// suivantes. Une valeur dont la fiche est archivée n'est pas rouverte (le patient garde sa saisie, la liste garde son choix). Rend les libellés ajoutés.
List<String> enrichirElementsMedicaux(Magasin m, {Iterable<String> allergies = const [], Iterable<String> antecedents = const []}) {
  final col = m.collection(colElementsReference);
  final ajoutes = <String>[];
  for (final (liste, valeurs) in [(refListeAllergies, allergies), (refListeAntecedents, antecedents)]) {
    final graine = liste == refListeAllergies ? patAllergies : patAntecedents;
    final connues = [...graine, for (final f in col.toutes) if (f['liste'] == liste) '${f['libelle']}'];
    for (final l in refNouvelles(valeurs, connues)) {
      col.inserer({'id': refIdElement(liste, l), 'liste': liste, 'libelle': l, 'statut': 'actif', 'origine': 'saisie'}, prefixe: 'ELR');
      ajoutes.add(l);
    }
  }
  return ajoutes;
}

/// `m1-elements-medicaux` — « Éléments médicaux » (Direction, 23/11/2026) : les référentiels d'ALLERGIES et d'ANTÉCÉDENTS que lisent le formulaire d'ouverture du dossier patient, la fiche
/// « Antécédents & allergies », les filtres et la prescription. Créer, modifier, rechercher, archiver (RG-14 : jamais supprimer) ; un doublon est refusé et nommé.
///
/// Écran ajouté au ruban (Soins, Patients & Dossier médical) par `DonneesNavigation.adapterManifeste` ; ses droits sont ceux de « Antécédents & allergies » (écran voisin du même module).
class EcranElementsMedicaux extends StatefulWidget with EcranMaquette {
  const EcranElementsMedicaux({super.key});

  @override
  String get titre => 'Éléments médicaux';

  @override
  String get description => 'Les listes d’allergies et d’antécédents proposées à l’ouverture du dossier patient : créer, modifier, archiver.';

  @override
  String get regle =>
      'Ces listes sont proposées, jamais imposées : à l’ouverture d’un dossier, une allergie ou un antécédent absent de la liste se saisit librement et s’ajoute ici pour les saisies suivantes. Un élément archivé n’est plus proposé mais reste lisible sur les dossiers qui le portent (RG-14). Modifier un libellé ne réécrit pas les dossiers déjà saisis. Un doublon est refusé.';

  @override
  State<EcranElementsMedicaux> createState() => _EtatElementsMedicaux();
}

class _EtatElementsMedicaux extends State<EcranElementsMedicaux> {
  bool _amorce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_amorce) return;
    _amorce = true;
    final c = ContexteEcran.of(context);
    // L'amorçage est une ÉCRITURE : seul un profil qui peut écrire la déclenche ; les autres lisent la liste d'attente (la liste en vigueur des formulaires).
    if (c.droit.editer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) amorcerElementsMedicaux(c.magasin);
      });
    }
  }

  static List<Fiche> _medicaux(List<Fiche> l) => [for (final f in l) if (refListesElementsMedicaux.contains(f['liste'])) f];

  static List<ChampDef> _champs(ContexteEcran c, Fiche? e) => [
        if (e == null)
          const ChampDef(
              nom: 'liste',
              libelle: 'Nature',
              type: TypeChamp.select,
              requis: true,
              options: [OptionChamp(refListeAllergies, 'Allergie'), OptionChamp(refListeAntecedents, 'Antécédent')]),
        const ChampDef(nom: 'libelle', libelle: 'Libellé', requis: true, col: ColChamp.plein, aide: 'Le libellé tel qu’il sera proposé à la saisie du dossier. Un libellé déjà présent (même sans accent ni majuscule) est refusé.'),
      ];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection(colElementsReference);
    return ListenableBuilder(
        listenable: col,
        builder: (context, _) {
          final actifs = _medicaux(col.actives);
          final archives = _medicaux(col.archivees);
          int n(List<Fiche> l, String liste) => l.where((f) => f['liste'] == liste).length;
          List<ColonneTableau> colonnes() => [
                ColonneTableau(cle: 'liste', libelle: 'Nature', texte: (r) => _libellesListes['${r['liste']}'] ?? '${r['liste']}', rendu: (_, r) => BadgeSigh(_libellesListes['${r['liste']}'] ?? '${r['liste']}', ton: r['liste'] == refListeAllergies ? TonSigh.attention : TonSigh.navy)),
                const ColonneTableau(cle: 'libelle', libelle: 'Élément'),
                ColonneTableau(cle: 'origine', libelle: 'Origine', texte: (r) => patVrai(r['graine']) ? 'Liste d’attente' : 'Ajouté', rendu: (_, r) => Text(patVrai(r['graine']) ? 'Liste d’attente' : 'Ajouté')),
                ColonneTableau(cle: 'statut', libelle: 'Statut', texte: (r) => r['statut'] == 'archive' ? 'Archivé' : 'Actif', rendu: (_, r) => BadgeSigh(r['statut'] == 'archive' ? 'Archivé' : 'Actif', ton: r['statut'] == 'archive' ? TonSigh.neutre : TonSigh.succes)),
              ];
          final filtres = [
            FiltreTableau(nom: 'liste', libelle: 'Nature', options: [for (final e in _libellesListes.entries) OptionChamp(e.key, e.value)]),
          ];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            bandeauLectureSeule(c),
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Allergies proposées', valeur: nombre(n(actifs, refListeAllergies)), icone: LucideIcons.triangleAlert, ton: TonSigh.attention),
              KpiSigh(libelle: 'Antécédents proposés', valeur: nombre(n(actifs, refListeAntecedents)), icone: LucideIcons.heartPulse, ton: TonSigh.navy),
              KpiSigh(libelle: 'Éléments archivés', valeur: nombre(archives.length), icone: LucideIcons.archive, ton: TonSigh.neutre),
            ]),
            const SizedBox(height: 16),
            OngletsSigh(onglets: [
              OngletDef(
                  id: 'actifs',
                  libelle: 'Éléments proposés',
                  compte: actifs.length,
                  construire: (ctx) => RegistreM1(
                      collection: col,
                      colonnes: colonnes(),
                      filtres: filtres,
                      entite: 'Élément',
                      libelleNouveau: 'Nouvel élément',
                      titreNouveau: 'Nouvel élément médical',
                      titreModification: 'Modifier l’élément',
                      champs: _champs,
                      valeursInitiales: (_) => const {'liste': refListeAllergies},
                      lignes: (cc, toutes) => _medicaux(toutes),
                      libelleRecherche: 'Rechercher une allergie ou un antécédent…',
                      messageVide: 'Aucun élément : ils se créent ici ou à la saisie d’un dossier.',
                      triInitial: 'libelle',
                      libelleArchiver: 'Archiver',
                      messageArchive: 'Élément archivé : il n’est plus proposé.',
                      titreArchivage: (f) => 'Archiver « ${f['libelle']} » ?',
                      refuser: (cc, saisie, existante) {
                        final liste = '${existante?['liste'] ?? saisie['liste']}';
                        final graine = ListesReference.valeurs(liste == refListeAllergies ? 'listes.m1.allergies' : 'listes.m1.antecedents');
                        final r = refRefuser(liste, saisie['libelle'], cc.magasin.collection(colElementsReference).toutes, graine: graine, sauf: existante?['id']);
                        return r == null ? null : '${r.code} — ${r.motif} ${r.geste}';
                      },
                      transformer: (cc, saisie, existante) {
                        final libelle = refLibelleSaisi(saisie['libelle']);
                        if (existante != null) return {'libelle': libelle};
                        final liste = '${saisie['liste']}';
                        return {'id': refIdElement(liste, libelle), 'liste': liste, 'libelle': libelle, 'origine': 'ecran'};
                      })),
              OngletDef(
                  id: 'archives',
                  libelle: 'Archivés',
                  compte: archives.length,
                  construire: (ctx) => RegistreM1(
                      collection: col,
                      archive: true,
                      colonnes: colonnes(),
                      filtres: filtres,
                      entite: 'Élément',
                      lignes: (cc, toutes) => _medicaux(toutes),
                      libelleRecherche: 'Rechercher parmi les éléments archivés…',
                      messageVide: 'Aucun élément archivé.',
                      triInitial: 'libelle')),
            ]),
          ]);
        });
  }
}
