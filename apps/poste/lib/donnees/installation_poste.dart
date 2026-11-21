import 'package:sigh_domaine/sigh_domaine.dart';

import 'magasin.dart';

/// LA DATE D'INSTALLATION DU POSTE ET LES ÉCHÉANCES QUI EN DÉCOULENT (Direction, 21/11/2026). Les règles sont au domaine (`cfb_installation_echeances.dart`) ; ici on LIT la
/// collection `installationClinique`, on ÉCRIT (une fois) et on JOURNALISE (RG-12). Un fileul lit la date de la mère (famille de configuration) et n'écrit jamais.

/// La date d'installation en force, ou `null` (jamais enregistrée : aucune échéance n'est alors écartée, comme avant).
DateTime? dateInstallationPoste(Magasin m) => cfbDateInstallation(m.collection(colInstallation).actives);

/// Les échéances ACTIVES qui existent à l'installation : ce que la liste, le calendrier, les compteurs et les notifications lisent.
List<Fiche> echeancesVisibles(Magasin m) => cfbEcheancesVisibles(m.collection('echeancesFiscales').actives, dateInstallationPoste(m));

/// ENREGISTRE la date d'installation à [auj], UNE fois : sans effet si elle existe déjà (jamais réécrite en silence) et sur un fileul. Écrit une ligne de journal nommée.
/// Rend la fiche écrite, ou `null`. À appeler au démarrage, avant le premier rendu.
Fiche? enregistrerInstallationPoste(Magasin m, DateTime auj, {bool fileul = false, String origine = 'premier démarrage'}) {
  final col = m.collection(colInstallation);
  final r = cfbEnregistrerInstallation(col.toutes, date: auj, acteur: m.utilisateur, maintenant: auj, fileul: fileul, origine: origine);
  if (!r.ok) return null;
  col.ajouterSansJournal(r.fiche!, notifier: true);
  m.journaliser('Date d’installation enregistrée', 'CFG', colInstallation, '${r.fiche!['id']}', null, {'dateInstallation': r.fiche!['dateInstallation'], 'origine': origine});
  return r.fiche;
}

/// CORRIGE la date d'installation : une VERSION de plus, motivée, la précédente reste (rien ne s'écrase). Rend le refus nommé, ou `null`.
CfbRefus? corrigerInstallationPoste(Magasin m, DateTime date, {required String motif, required DateTime auj, bool fileul = false}) {
  final col = m.collection(colInstallation);
  final avant = cfbInstallationEnForce(col.toutes)?['dateInstallation'];
  final r = cfbCorrigerInstallation(col.toutes, date: date, motif: motif, acteur: m.utilisateur, maintenant: auj, fileul: fileul);
  if (!r.ok) return r.refus;
  col.mettreAJour(r.precedenteId, r.patchPrecedente!, journaliser: false);
  col.ajouterSansJournal(r.fiche!);
  m.journaliser('Date d’installation corrigée', 'CFG', colInstallation, '${r.fiche!['id']}', {'dateInstallation': avant}, {'dateInstallation': r.fiche!['dateInstallation'], 'motif': r.fiche!['motif']});
  return null;
}

/// LA MISE EN PRODUCTION RÉINITIALISE LES ÉCHÉANCES : quand le jeu de démonstration est archivé ou vidé, la clinique « installe » son logiciel ce jour-là ; la date d'installation
/// devient [auj] (enregistrée si elle ne l'était pas, sinon une version corrigée et motivée). Les échéances antérieures ne sont ni supprimées ni archivées : elles sortent du champ
/// de la clinique ([cfbEcheancesVisibles]). Sans cela, retirer les paiements fictifs ferait passer toutes les échéances passées de l'exercice pour « en retard ».
void reinitialiserEcheancesPoste(Magasin m, DateTime auj, {String motif = 'Mise en production : le jeu de démonstration est retiré'}) {
  if (dateInstallationPoste(m) == null) {
    enregistrerInstallationPoste(m, auj, origine: 'mise en production');
    return;
  }
  final cour = dateInstallationPoste(m)!;
  if (isoJour(cour) == isoJour(auj)) return;
  corrigerInstallationPoste(m, auj, motif: motif, auj: auj);
}

/// LES ÉCHÉANCES DEPUIS L'INSTALLATION : pour l'exercice de [auj] et le suivant, si l'exercice n'a encore AUCUNE échéance (archivées comprises : un exercice déjà engendré ne l'est
/// pas deux fois), elles sont ENGENDRÉES depuis les obligations en vigueur au premier de chaque mois (règles de périodicité en base), SANS les périodes antérieures à l'installation et
/// sans quittance inventée. Ne fait rien tant que la date d'installation n'est pas enregistrée (poste d'avant), ni sur un fileul (la mère engendre, le fileul reçoit). Rend le nombre
/// d'échéances créées. À appeler au démarrage, avant le premier rendu.
int amorcerEcheancesPoste(Magasin m, DateTime auj, {bool fileul = false}) {
  final depuis = dateInstallationPoste(m);
  if (depuis == null || fileul) return 0;
  final ech = m.collection('echeancesFiscales');
  final obligations = m.collection('obligationsFiscales');
  if (obligations.toutes.isEmpty) return 0;
  final historique = m.collection('historiqueObligations');
  var total = 0;
  for (final annee in [auj.year, auj.year + 1]) {
    if (ech.toutes.any((e) => e['exercice'] is num && (e['exercice'] as num).toInt() == annee)) continue;
    final lignes = cfbGenEcheances(annee, obligations: obligations.toutes, historique: historique.toutes, aujourdhui: auj, sansReglement: true, depuis: depuis);
    for (final f in lignes) {
      ech.ajouterSansJournal({...f, 'id': 'ECH$annee-${f['id']}'}, notifier: false);
    }
    if (lignes.isNotEmpty) {
      m.journaliser('Échéances engendrées depuis l’installation', 'M12', 'echeancesFiscales', '$annee', null,
          {'exercice': annee, 'echeances': lignes.length, 'depuis': isoJour(depuis)});
      total += lignes.length;
    }
  }
  if (total > 0) ech.signaler();
  return total;
}
