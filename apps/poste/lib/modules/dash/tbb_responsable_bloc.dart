import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'tbb_commun.dart';

/// `dash-responsable-bloc` — « Tableau de bord — Responsable Bloc Opératoire » (demande de la Direction du 25/11/2026). Écran AJOUTÉ par le poste (la maquette n'a pas de
/// tableau propre à ce rôle) : accueil du rôle `responsable_bloc`. Lecture seule ; les règles de lecture sont au domaine (`tbb_responsable_bloc.dart`) : interventions du jour
/// et de la semaine, en cours, check-listes incomplètes, consentements non signés, comptes rendus à relire, occupation des salles, liste du jour et alertes. Aucune valeur
/// inventée : une collection vide se dit vide, une salle sans plage d'ouverture a une occupation « non calculable ».
class EcranDashResponsableBloc extends StatelessWidget with EcranMaquette {
  const EcranDashResponsableBloc({super.key});

  @override
  String get titre => 'Tableau de bord — Responsable Bloc Opératoire';

  @override
  String get description => 'Interventions du jour, dossiers opératoires incomplets, consentements à faire signer et occupation des salles — sans accès financier.';

  static const List<String> collections = [
    colInterventionsBloc, colSallesBloc, colConsentementsBloc, 'checklistsBloc', 'crOperatoires', 'cpa', 'crAnesthesie',
  ];

  @override
  Widget build(BuildContext context) => TableauTbb(
        collections: collections,
        construire: (c) {
          final r = tbbResponsableBloc(
              interventions: lire(c, colInterventionsBloc),
              salles: lire(c, colSallesBloc),
              consentements: lire(c, colConsentementsBloc),
              checklists: lire(c, 'checklistsBloc'),
              comptesRendus: lire(c, 'crOperatoires'),
              cpa: lire(c, 'cpa'),
              cra: lire(c, 'crAnesthesie'),
              auj: c.aujourdhui);
          return TbbDisposition(
            // Direction, 01/12/2026 : quatre cartes, jamais cinq — « Comptes rendus à relire » ne s’affiche plus (la carte « Alertes du bloc » le dit déjà ; le calcul reste).
            releve: TbbReleve(r.releve.regard, [for (final k in r.releve.kpis) if (k.libelle != 'Comptes rendus à relire') k]),
            raccourcis: [
              raccourci('m3-bloc-programmation', 'calendar-clock', 'Programmation du bloc', 'Salles, interventions, textes de consentement'),
              raccourci('m3-bloc-dossier', 'folder-open', 'Dossier opératoire', 'Consentement, CPA, check-listes, comptes rendus'),
              raccourci('m3-bloc-checklist', 'clipboard-check', 'Check-listes du bloc', 'Entrée et sortie de salle'),
              raccourci('m3-bloc-cro', 'file-text', 'Comptes rendus opératoires', 'Lecture'),
            ],
            parcours: const [
              ParcoursDef('Préparer et suivre une intervention', 'calendar-clock', action: 'Programmation du bloc', [
                EtapeDef('Programmer : salle, horaire, équipe', ecran: 'm3-bloc-programmation'),
                EtapeDef('Faire signer le consentement éclairé', ecran: 'm3-bloc-dossier', detail: 'Seul un texte de consentement validé peut être signé.'),
                EtapeDef('Check-liste d’entrée, puis de sortie', ecran: 'm3-bloc-checklist'),
                EtapeDef('Relire le compte rendu opératoire', ecran: 'm3-bloc-cro'),
              ]),
            ],
            sections: [
              CarteSigh(
                  titre: 'Alertes du bloc',
                  child: r.alertes.isEmpty
                      ? videCarte('Rien à signaler : aucun consentement manquant, aucune check-liste ni compte rendu en attente.', 'check-check')
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          for (final a in r.alertes)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(children: [
                                BadgeSigh(nombre(a.nombre), ton: tonDe(a.ton), icone: LucideIcons.triangleAlert),
                                const SizedBox(width: 10),
                                Expanded(child: Text(a.libelle)),
                                if (c.ouvre?.call(a.ecran) ?? true) lienIcone('Ouvrir', 'arrow-right', () => c.aller(a.ecran)),
                              ]),
                            ),
                        ])),
              const SizedBox(height: 20),
              deuxColonnes([
                CarteSigh(
                    titre: 'Interventions du jour',
                    child: r.duJour.isEmpty
                        ? videCarte('Aucune intervention n’est programmée aujourd’hui.', 'calendar')
                        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            for (final i in r.duJour)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    Text(i.heure, style: const TextStyle(fontWeight: FontWeight.w600)),
                                    const SizedBox(width: 10),
                                    Expanded(child: Text('${i.patient} — ${i.acte}')),
                                    BadgeSigh(i.etat, ton: TonSigh.info),
                                  ]),
                                  Text(i.salle.isEmpty ? 'Salle non renseignée' : i.salle, style: const TextStyle(fontSize: 12)),
                                  if (i.manques.isNotEmpty) Text('À compléter : ${i.manques.join(', ')}', style: const TextStyle(fontSize: 12)),
                                ]),
                              ),
                          ])),
                CarteSigh(
                    titre: 'Occupation des salles (semaine du ${dateFR(DateTime.parse(r.semaineDu))} au ${dateFR(DateTime.parse(r.semaineAu))})',
                    child: r.occupation.isEmpty
                        ? videCarte('Aucune salle d’opération n’est enregistrée (écran « Programmation du bloc », onglet des salles).', 'door-open')
                        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            for (final o in r.occupation)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(children: [
                                  Expanded(child: Text(o.salle)),
                                  Text('${nombre(o.interventions)} intervention(s)', style: const TextStyle(fontSize: 12)),
                                  const SizedBox(width: 10),
                                  BadgeSigh(o.taux == null ? 'non calculable' : pourcent(o.taux, 0), ton: o.taux == null ? TonSigh.neutre : TonSigh.navy),
                                ]),
                              ),
                            const SizedBox(height: 6),
                            const NoteSigh('Une salle sans plage d’ouverture n’a pas de taux d’occupation : la renseigner dans la fiche de la salle.', icone: LucideIcons.info),
                          ])),
              ]),
              const SizedBox(height: 20),
              const CarteSigh(
                  titre: 'Ce que votre profil ne voit pas',
                  child: NoteSigh(
                      'Vous tenez le bloc : programmation, dossier opératoire, check-listes, consentements. Les comptes rendus opératoires et d’anesthésie, les dossiers des '
                      'patients et le planning des gardes se lisent sans se modifier. Aucun accès financier — ni caisse, ni facturation, ni comptabilité —, ni ressources '
                      'humaines, ni paramétrage, ni administration du système.',
                      icone: LucideIcons.shield)),
            ],
          );
        },
      );
}
