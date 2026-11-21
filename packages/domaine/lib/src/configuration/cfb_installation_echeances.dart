/// LA DATE D'INSTALLATION DU LOGICIEL ET LES ÉCHÉANCES QUI EN DÉCOULENT (Direction, 21/11/2026).
///
/// « Quand on installe le logiciel dans une clinique, les échéances fiscales et de paiement se réinitialisent : la liste et le calendrier donnent les échéances FUTURES et non
/// plus les passées. Le système détermine la date de l'installation pour recalculer ses échéances, et elles sont intégrées dans la notification. »
///
/// Ce que le mécanisme existant faisait déjà : les OBLIGATIONS (collection `obligationsFiscales`, versionnée par date d'effet, amorcée par le calendrier confirmé) portent la
/// périodicité, le jour et le mois ; les échéances (`echeancesFiscales`) en sont ENGENDRÉES ([cfbGenEcheances]) et RÉGÉNÉRÉES quand une obligation change ([cfbRegenererEcheances]).
/// Ce que ce fichier ajoute, sans rien dupliquer :
///  1. la DATE D'INSTALLATION, enregistrée UNE fois en base (collection [colInstallation], une fiche par VERSION : une correction est une version de plus, motivée, jamais
///     un écrasement), jamais une constante ;
///  2. la règle « les périodes antérieures à l'installation n'existent pas » ([cfbEcheanceExiste], [cfbEcheancesVisibles]) : la liste, le calendrier, les compteurs et les
///     notifications ne lisent que des échéances échues à partir de l'installation ;
///  3. les RAPPELS d'échéance ([cfbRappelsEcheances]) : ce que le centre de notifications affiche, CALCULÉ à chaque lecture depuis les échéances. Une date qui change
///     (obligation modifiée, échéance régénérée) ou un paiement validé change donc le rappel tout seul : il se crée, se met à jour et se retire sans geste de plus.
///
/// Fonctions PURES : l'appelant (le poste) écrit et journalise (RG-12). Un refus se nomme (code, motif, geste). Un fileul lit, la mère décide : la collection fait partie de
/// la configuration que la mère diffuse (`cfbEssentielles`).
library;

import '../comptabilite/cpc_echeances.dart' show CpcSeuilsEcheance, cpcCalculerEtat, cpcJoursAvant;
import '../format/format_fr.dart' show dateFR;
import 'cfa_regles.dart' show CfaFiche;
import 'cfb_fiscal_date.dart' show CfbRefus, cfbControleFileul, isoJour;

/// La famille des obligations de l'AIB dans le calendrier confirmé (`famille` = préfixe du code de l'obligation) : l'écran « Validations de l'AIB » y règle l'échéance.
const String cfbFamilleAib = 'AIB';

/// La collection de la date d'installation (une fiche par version, la plus haute en force).
const String colInstallation = 'installationClinique';

String _horodatage(DateTime d) => d.toUtc().toIso8601String();

/// La fiche d'installation EN FORCE : la version la plus haute parmi les fiches actives ; `null` quand la date n'est pas encore enregistrée.
CfaFiche? cfbInstallationEnForce(Iterable<CfaFiche> fiches) {
  CfaFiche? meilleure;
  var n = -1;
  for (final f in fiches) {
    if (f['statut'] == 'archive' || '${f['dateInstallation'] ?? ''}'.isEmpty) continue;
    final v = f['version'] is num ? (f['version'] as num).toInt() : 0;
    if (v > n) {
      n = v;
      meilleure = f;
    }
  }
  return meilleure;
}

/// La date d'installation en force, ou `null` (poste dont la date n'est pas encore connue : rien n'est alors écarté, comme avant).
DateTime? cfbDateInstallation(Iterable<CfaFiche> fiches) {
  final f = cfbInstallationEnForce(fiches);
  if (f == null) return null;
  return DateTime.tryParse(isoJour(f['dateInstallation']));
}

/// Ce qu'une écriture de la date d'installation rend : un refus, ou la fiche à écrire (et, pour une correction, le patch de la version remplacée).
class CfbEcritureInstallation {
  const CfbEcritureInstallation({this.refus, this.fiche, this.patchPrecedente, this.precedenteId});
  final CfbRefus? refus;
  final CfaFiche? fiche;
  final CfaFiche? patchPrecedente;
  final String? precedenteId;
  bool get ok => refus == null;
}

/// ENREGISTRER la date d'installation, UNE fois (premier démarrage ou première installation de la clinique) : la date vient de l'horloge du poste, l'auteur est nommé.
/// Refus nommés : `FILEUL_LECTURE_SEULE` (la date est celle de la mère), `INSTALLATION_DEJA_ENREGISTREE` (jamais modifiée en silence : une correction est
/// [cfbCorrigerInstallation]).
CfbEcritureInstallation cfbEnregistrerInstallation(Iterable<CfaFiche> existantes,
    {required DateTime date, required String acteur, required DateTime maintenant, bool fileul = false, String origine = 'premier démarrage'}) {
  final f = cfbControleFileul(fileul);
  if (f != null) return CfbEcritureInstallation(refus: f);
  final deja = cfbInstallationEnForce(existantes);
  if (deja != null) {
    return CfbEcritureInstallation(
        refus: CfbRefus('INSTALLATION_DEJA_ENREGISTREE', 'Le logiciel est installé depuis le ${dateFR(DateTime.parse(isoJour(deja['dateInstallation'])))} : cette date ne se réenregistre pas.',
            'Une erreur de saisie se corrige par une nouvelle version motivée (« Corriger la date d’installation »).'));
  }
  return CfbEcritureInstallation(fiche: {
    'id': 'INST-1',
    'statut': 'actif',
    'version': 1,
    'dateInstallation': isoJour(date),
    'origine': origine,
    'enregistreePar': acteur,
    'enregistreeLe': _horodatage(maintenant),
  });
}

/// CORRIGER la date d'installation : une VERSION de plus (la précédente reste, marquée remplacée : rien ne s'écrase), avec un motif obligatoire. Refus nommés :
/// `FILEUL_LECTURE_SEULE`, `INSTALLATION_INCONNUE` (rien à corriger), `MOTIF_REQUIS`, `DATE_FUTURE` (le logiciel ne peut pas être installé demain), `INSTALLATION_INCHANGEE`.
CfbEcritureInstallation cfbCorrigerInstallation(Iterable<CfaFiche> existantes,
    {required DateTime date, required String motif, required String acteur, required DateTime maintenant, bool fileul = false}) {
  final f = cfbControleFileul(fileul);
  if (f != null) return CfbEcritureInstallation(refus: f);
  final cour = cfbInstallationEnForce(existantes);
  if (cour == null) {
    return const CfbEcritureInstallation(refus: CfbRefus('INSTALLATION_INCONNUE', 'La date d’installation n’est pas encore enregistrée.', 'Elle s’enregistre au premier démarrage du poste de la clinique.'));
  }
  if (motif.trim().isEmpty) {
    return const CfbEcritureInstallation(refus: CfbRefus('MOTIF_REQUIS', 'Le motif de la correction est obligatoire.', 'Dire pourquoi la date d’installation change (elle est consignée au journal).'));
  }
  final jour = isoJour(date);
  if (jour.compareTo(isoJour(maintenant)) > 0) {
    return const CfbEcritureInstallation(refus: CfbRefus('DATE_FUTURE', 'La date d’installation ne peut pas être postérieure à aujourd’hui.', 'Saisir la date réelle de l’installation.'));
  }
  if (jour == isoJour(cour['dateInstallation'])) {
    return const CfbEcritureInstallation(refus: CfbRefus('INSTALLATION_INCHANGEE', 'La date saisie est déjà celle de l’installation.', 'Saisir une autre date, ou ne rien changer.'));
  }
  final n = (cour['version'] is num ? (cour['version'] as num).toInt() : 1) + 1;
  return CfbEcritureInstallation(
    precedenteId: '${cour['id']}',
    patchPrecedente: {'remplaceeLe': _horodatage(maintenant), 'remplaceePar': acteur},
    fiche: {
      'id': 'INST-$n',
      'statut': 'actif',
      'version': n,
      'dateInstallation': jour,
      'origine': 'correction',
      'motif': motif.trim(),
      'enregistreePar': acteur,
      'enregistreeLe': _horodatage(maintenant),
    },
  );
}

/// UNE ÉCHÉANCE EXISTE-T-ELLE ? Une échéance échue AVANT l'installation n'existe pas : la clinique n'avait pas encore le logiciel. Date d'installation inconnue : toutes existent.
/// La comparaison se fait au jour, sur l'échéance retenue (reportée au jour ouvrable le cas échéant).
bool cfbEcheanceExiste(CfaFiche e, DateTime? installation) {
  if (installation == null) return true;
  final d = '${e['echeance'] ?? ''}';
  if (d.isEmpty) return true;
  return isoJour(d).compareTo(isoJour(installation)) >= 0;
}

/// Les échéances ACTIVES qui existent à la date d'installation donnée : ce que la liste, le calendrier, les compteurs et les notifications lisent. Les échéances antérieures
/// ne sont ni supprimées ni archivées (RG-14) : elles sont simplement hors du champ de la clinique.
List<CfaFiche> cfbEcheancesVisibles(Iterable<CfaFiche> echeances, DateTime? installation) =>
    [for (final e in echeances) if (e['statut'] != 'archive' && cfbEcheanceExiste(e, installation)) e];

/// Le niveau d'un rappel d'échéance : `retard` (dépassée et non réglée), `proche` (paiement sous le délai réglé), `declaration` (déclaration à préparer).
class CfbRappelEcheance {
  const CfbRappelEcheance(this.cle, this.niveau, this.code, this.libelle, this.echeance, this.jours, this.declaration);

  /// Clé stable de la notification : l'identifiant de l'échéance (une échéance régénérée à une autre date est une autre fiche, donc un autre rappel).
  final String cle;
  final String niveau, code, libelle, echeance;
  final int jours;
  final String? declaration;

  String get titre => switch (niveau) {
        'retard' => '$libelle : échéance dépassée',
        'proche' => '$libelle : à payer le ${_dateFr(echeance)}',
        _ => '$libelle : déclaration à préparer',
      };
  String get detail => switch (niveau) {
        'retard' => 'Échéance au ${_dateFr(echeance)}. Une pénalité court.',
        'proche' => 'Échéance au ${_dateFr(echeance)}, ${jours == 0 ? 'aujourd’hui' : 'dans $jours jour(s)'}.',
        _ => 'Échéance au ${_dateFr(echeance)}, dans $jours jour(s)${declaration == null || declaration!.isEmpty ? '' : ' : $declaration'}.',
      };
}

String _dateFr(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : dateFR(d);
}

/// LES RAPPELS d'échéance à [aujourdhui], CALCULÉS (jamais stockés) : les échéances qui existent à l'installation, non payées, dont l'état calculé est « en retard », « à payer »
/// (sous le délai des Paramètres) ou « déclaration attendue ». Rien d'une échéance payée ni d'une période antérieure à l'installation. Triés par date.
List<CfbRappelEcheance> cfbRappelsEcheances(Iterable<CfaFiche> echeances, {required DateTime? installation, required DateTime aujourdhui, CpcSeuilsEcheance? seuils}) {
  final out = <CfbRappelEcheance>[];
  for (final e in cfbEcheancesVisibles(echeances, installation)) {
    final etat = cpcCalculerEtat(e, aujourdhui, seuils: seuils);
    final niveau = switch (etat) { 'en_retard' => 'retard', 'a_payer' => 'proche', 'declaration' => 'declaration', _ => null };
    if (niveau == null) continue;
    final d = e['declaration'];
    out.add(CfbRappelEcheance('${e['id']}', niveau, '${e['code']}', '${e['libelle'] ?? e['code']}', '${e['echeance']}', cpcJoursAvant(aujourdhui, e['echeance']), d == null ? null : '$d'));
  }
  out.sort((a, b) => a.echeance.compareTo(b.echeance));
  return out;
}
