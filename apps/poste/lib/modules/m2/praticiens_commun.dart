import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';

/// LES PRATICIENS DES LISTES DU PARCOURS PATIENT (Direction, 06/12/2026 : sur un poste installé, la collection `soignants` est livrée VIDE ; les listes « Praticien attendu »,
/// « Prescripteur », « Exécutant », « Médecin » qui ne lisaient qu'elle n'offraient donc personne, alors que le médecin et l'infirmier étaient saisis en RH).
///
/// UNE lecture : les soignants habilités (« Sécurité > Soignants ») ET les agents ACTIFS du personnel (RH), sans doublon (la fiche de soignant l'emporte sur celle de l'agent
/// qu'elle désigne par `personnelId`, ou qui porte le même nom). Un agent du personnel est présenté sous la forme d'une fiche de soignant : son identifiant est celui de sa
/// fiche d'agent, sa qualité est sa FONCTION, et ses capacités (« prescrit », « exécute ») sont LUES de la table des capacités par fonction (`secHabilitationsMetier`,
/// engendrée : la même que l'onglet « Habilitations métier »). Aucune fonction n'est écrite ici ; jamais un droit : c'est la fonction de l'agent qui le range dans une liste,
/// le rôle de la session n'y est pour rien.
///
/// Les listes d'examens (imagerie, laboratoire) gardent leurs fonctions propres dans `m5/dem_commun.dart` (`praticiensPrescripteurs`, `praticiensImagerie`).

/// La ligne de la table des capacités d'une fonction (`secHabilitationsMetier`, la lecture exportée de `D.CAPACITES`) ; vide pour une fonction inconnue : ce qu'on ne sait pas
/// n'ouvre rien.
Map<String, Object?> _capacite(Object? fonction) =>
    secHabilitationsMetier().where((x) => x['fonction'] == '${fonction ?? ''}').firstOrNull ?? const <String, Object?>{};

/// La fonction prescrit-elle (au moins une nature de prescription) ?
bool fonctionPrescrit(Object? fonction) => ((_capacite(fonction)['prescrire'] as num?) ?? 0) > 0;

/// La fonction exécute-t-elle les soins prescrits ?
bool fonctionExecute(Object? fonction) => _capacite(fonction)['soins'] == true;

/// La fonction est-elle celle d'un MÉDECIN ? Lu de la table des capacités : la fonction qui peut prescrire une hospitalisation (médecin, chirurgien) — la sage-femme et
/// l'infirmier ne le peuvent pas.
bool fonctionMedicale(Object? fonction) => mobPeutPrescrire('${fonction ?? ''}', 'hospitalisation');

/// La fonction est-elle paramédicale (infirmier, sage-femme, aide-soignant) ? La liste est celle du tableau du surveillant (`tbbFonctionsParamedicales`), pas une copie.
bool fonctionParamedicale(Object? fonction) => tbbFonctionsParamedicales.contains('${fonction ?? ''}');

String _nom(Fiche f) {
  final n = '${f['nomComplet'] ?? ''}'.trim();
  return n.isNotEmpty ? n : '${f['nom'] ?? ''} ${f['prenom'] ?? ''}'.trim();
}

/// Le poste SAISI sur la fiche, rien d'autre : le tiret du libellé ne s'écrit que si le poste existe (jamais « Nom — » ni un poste déduit).
String _poste(Fiche f) => '${f['poste'] ?? ''}'.trim();

/// La qualité d'un praticien : la qualité de sa fiche de soignant, à défaut la fonction de sa fiche d'agent.
String qualitePraticien(Fiche f) => '${f['qualite'] ?? f['fonction'] ?? ''}';

bool praticienPrescrit(Fiche f) => f['prescrit'] == true;
bool praticienExecute(Fiche f) => f['execute'] == true;
bool praticienEstMedecin(Fiche f) => fonctionMedicale(qualitePraticien(f));
bool praticienParamedical(Fiche f) => fonctionParamedicale(qualitePraticien(f));

/// Qui intervient à DOMICILE (Direction, 06/12/2026) : le médecin, l'infirmier et la sage-femme — c'est-à-dire qui prescrit ou exécute les soins.
bool praticienDomicile(Fiche f) => praticienPrescrit(f) || praticienExecute(f);

/// TOUS LES PRATICIENS : les soignants habilités et les agents actifs du personnel dont la fonction prescrit, exécute ou est paramédicale, présentés comme des soignants.
/// Chaque groupe garde l'ORDRE DE SA COLLECTION (celui que les listes avaient). Un agent déjà habilité (même `personnelId`, ou même nom) n'apparaît qu'une fois.
///
/// [personnelDabord] : `false` (défaut) pour les listes qui lisaient les SOIGNANTS (identifiant du soignant, son nom) — la fiche de soignant l'emporte, le personnel complète ;
/// `true` pour les listes qui lisaient le PERSONNEL par son nom (médecin d'un rendez-vous, infirmier référent) — la fiche d'agent l'emporte, avec le nom que les fiches déjà
/// écrites portent, et les soignants habilités sans fiche d'agent complètent.
List<Fiche> praticiens(Magasin m, {bool personnelDabord = false}) {
  Fiche deSoignant(Fiche s) => {...s, 'nomComplet': _nom(s), 'poste': _poste(s)};
  Fiche deAgent(Fiche e) {
    final f = e['fonction'];
    return {
      'id': e['id'],
      'personnelId': e['id'],
      'nomComplet': _nom(e),
      'poste': _poste(e),
      'qualite': f,
      'fonction': f,
      'prescrit': fonctionPrescrit(f),
      'execute': fonctionExecute(f),
      // Aucun secteur : la fiche d'agent n'en porte pas, et l'absence de secteur n'écarte jamais un soignant (`secSoignantHabiliteAuSecteur`).
      'secteurs': const <Object?>[],
      'statut': 'actif',
      'origine': 'personnel',
    };
  }

  // UN AGENT SORTI N'EST JAMAIS PROPOSÉ (Direction, 07/12/2026) : départ clôturé en RH (`statutEmploi` « sorti » ou date de sortie écrite), ni par sa fiche d'agent ni par sa fiche de
  // soignant rattachée ; toutes les listes de praticiens qui lisent cette fonction l'écartent.
  bool sorti(Fiche e) => agentSortiPraticien(e);
  final sortis = {for (final e in m.collection('personnel').actives) if (sorti(e)) '${e['id']}'};
  bool agentRetenu(Fiche e) => !sorti(e) && (fonctionPrescrit(e['fonction']) || fonctionExecute(e['fonction']) || fonctionParamedicale(e['fonction']));
  final soignants = [for (final s in m.collection('soignants').actives) if (!sortis.contains('${s['personnelId'] ?? ''}')) s];
  final agents = [for (final e in m.collection('personnel').actives) if (agentRetenu(e)) e];
  final out = <Fiche>[];
  final noms = <String>{};
  bool nouveau(Fiche f) => _nom(f).isNotEmpty && noms.add(normaliser(_nom(f)));
  if (personnelDabord) {
    final ids = {for (final e in agents) '${e['id']}'};
    for (final e in agents) {
      if (nouveau(e)) out.add(deAgent(e));
    }
    for (final s in soignants) {
      if (ids.contains('${s['personnelId'] ?? ''}')) continue;
      if (nouveau(s)) out.add(deSoignant(s));
    }
    return out;
  }
  final lies = <String>{};
  for (final s in soignants) {
    if (!nouveau(s)) continue;
    if ('${s['personnelId'] ?? ''}'.isNotEmpty) lies.add('${s['personnelId']}');
    out.add(deSoignant(s));
  }
  for (final e in agents) {
    if (lies.contains('${e['id']}')) continue;
    if (nouveau(e)) out.add(deAgent(e));
  }
  return out;
}

/// UN AGENT SORTI (Direction, 07/12/2026) : départ clôturé en RH (`statutEmploi` « sorti » ou date de sortie écrite). LA lecture partagée : les listes qui complètent
/// [praticiens] par d'autres agents du personnel (spécialités : kinésithérapeute, orthophoniste, référent) l'appliquent aussi (Spécification Spécialités, 08/12/2026).
bool agentSortiPraticien(Fiche e) => e['statutEmploi'] == 'sorti' || '${e['dateSortie'] ?? ''}'.trim().isNotEmpty;

/// Les agents ACTIFS du personnel qui peuvent figurer dans une liste de praticiens : ni archivés, ni sortis.
List<Fiche> agentsEnPoste(Magasin m) => [for (final e in m.collection('personnel').actives) if (!agentSortiPraticien(e)) e];

/// Le libellé d'un praticien : « nom — poste » ; le nom seul quand la fiche ne porte ni poste ni fonction (jamais « Nom — » ni « Nom — null »).
String libelleDePraticien(Fiche f) => _poste(f).isEmpty ? _nom(f) : '${_nom(f)} — ${_poste(f)}';

/// Les options d'une liste dont la valeur est l'IDENTIFIANT du praticien.
List<OptionChamp> optionsPraticiensParId(Magasin m, [bool Function(Fiche)? filtre]) =>
    [for (final x in praticiens(m)) if (filtre == null || filtre(x)) OptionChamp('${x['id']}', libelleDePraticien(x))];

/// Les options d'une liste dont la valeur est le NOM du praticien ([avecPoste] : le libellé porte le poste).
List<OptionChamp> optionsPraticiensParNom(Magasin m, bool Function(Fiche) filtre, {bool avecPoste = false, bool personnelDabord = false}) =>
    [for (final x in praticiens(m, personnelDabord: personnelDabord)) if (filtre(x)) OptionChamp(_nom(x), avecPoste ? libelleDePraticien(x) : _nom(x))];

/// La fiche d'un praticien par son identifiant (soignant habilité ou agent du personnel).
Fiche? praticienParId(Magasin m, Object? id) {
  if (id == null || '$id'.isEmpty) return null;
  return praticiens(m).where((x) => x['id'] == id).firstOrNull;
}

/// Le nom d'un praticien par son identifiant ; « — » s'il est introuvable.
String nomDePraticien(Magasin m, Object? id) => praticienParId(m, id)?['nomComplet']?.toString() ?? '—';
