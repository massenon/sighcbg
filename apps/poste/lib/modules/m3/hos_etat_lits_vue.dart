import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/chambres_poste.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m2/cs_modale.dart';

/// L'ÉTAT DES LITS À L'ÉCRAN (Direction, 06/12/2026) : « à nettoyer » après une sortie, « hors service », « fin de bionettoyage ». Les règles sont dans
/// `packages/domaine/lib/src/hospitalisation/hos_etat_lits.dart` ; l'état est écrit sur la fiche du lit (collection `lits`), jamais sur l'admission.

/// La fiche active du lit [libelle] (« A1 LIT1 ») ; `null` : le plan par défaut, sans fiche (le lit est alors disponible).
Fiche? ficheDuLit(Magasin m, Object? libelle) => m.collection(ChambresPoste.colLits).actives.where((l) => '${l['code']}' == '$libelle').firstOrNull;

HosEtatLit etatDuLit(Magasin m, Object? libelle) => hosEtatDuLit(ficheDuLit(m, libelle));

/// La couleur du point d'un lit LIBRE au plan : disponible, à nettoyer, hors service.
Color couleurEtatLit(HosEtatLit e) => switch (e.code) {
      hosLitANettoyer => JetonsShell.info500,
      hosLitHorsService => JetonsShell.slate400,
      _ => JetonsShell.success500,
    };

/// Le refus d'une admission sur un lit qui n'est pas disponible (texte nommé), ou `null`.
String? refusLitNonDisponible(Magasin m, Object? libelle) => hosRefusLitNonDisponible('$libelle', ficheDuLit(m, libelle))?.message;

/// La sortie d'un patient rend son lit À NETTOYER. Rend l'annulation (le lit retrouve son état) ; sans fiche de lit, rien n'est écrit.
///
/// INT-HOS-02 (Direction, 07/12/2026) : le lit libéré crée AUSSI la tâche de bionettoyage de « RH → Sécurité & entretien » (opération d'hygiène planifiée, au lieu du lit,
/// liste de contrôle reprise de la dernière opération : `hosTacheBionettoyage`). [cause] : « sortie », « décès », « transfert ». L'annulation retire les deux.
VoidCallback? marquerLitANettoyer(ContexteEcran c, Object? libelle, {Object? admissionId, String cause = 'sortie'}) {
  ChambresPoste.assurer(c.magasin);
  final lit = ficheDuLit(c.magasin, libelle);
  if (lit == null) return null;
  final patch = hosPatchLitANettoyer(lit, acteur(c).nom, c.aujourdhui, admissionId: admissionId);
  if (patch.isEmpty) return null;
  final annulerLit = c.magasin.collection(ChambresPoste.colLits).mettreAJour(lit['id'], patch);
  final annulerTache = creerTacheBionettoyage(c, '$libelle', admissionId: admissionId, cause: cause);
  return () {
    annulerTache?.call();
    annulerLit();
  };
}

/// La tâche de bionettoyage du lit [libelle] (voir [marquerLitANettoyer]) ; `null` si une tâche planifiée existe déjà pour ce lit et ce séjour. Rend l'annulation.
VoidCallback? creerTacheBionettoyage(ContexteEcran c, String libelle, {Object? admissionId, String cause = 'sortie'}) {
  final m = c.magasin;
  final col = m.collection(hosColHygiene);
  final adm = admissionId == null ? null : m.collection('admissions').parId(admissionId);
  final chambre = hosTousLits().where((l) => l.label == libelle).map((l) => l.chambre.code).firstOrNull ?? '';
  final tache = hosTacheBionettoyage(
      lit: libelle,
      chambre: chambre,
      admissionId: admissionId,
      reference: '${adm?['reference'] ?? ''}',
      cause: cause,
      agent: acteur(c).nom,
      maintenant: c.aujourdhui,
      operationsExistantes: col.toutes);
  if (tache == null) return null;
  final r = col.inserer({
    'statut': 'actif',
    'reference': numeroSuivant('rh.operations-hygiene', date: c.aujourdhui, existants: col.toutes),
    ...tache,
    'executions': const <Object?>[],
  }, prefixe: 'HYG');
  m.journaliser('Tâche de bionettoyage créée', 'M3', 'Lit', libelle, null, {'cause': cause, 'operation': r.fiche['id']});
  return r.annuler;
}

/// Les gestes sur un lit LIBRE, au plan des lits : fin de bionettoyage, mise hors service, remise en service. Absents sans le droit d'écrire, ou sans objet.
List<Widget> boutonsEtatLit(BuildContext ecran, ContexteEcran c, String libelle, VoidCallback fermer) {
  if (!c.droit.editer) return const [];
  final lit = ficheDuLit(c.magasin, libelle);
  if (lit == null) return const [];
  final col = c.magasin.collection(ChambresPoste.colLits);
  final etat = hosEtatDuLit(lit).code;
  void ecrire(Fiche Function() patch, String message) {
    try {
      final annuler = col.mettreAJour(lit['id'], patch());
      fermer();
      ToastsSigh.afficher(ecran, message, type: TypeToast.succes, detail: 'Lit $libelle', annuler: annuler);
    } on RefusLit catch (r) {
      ToastsSigh.afficher(ecran, r.motif, type: TypeToast.erreur, detail: '${r.geste} (${r.code})');
    }
  }

  return [
    if (etat == hosLitANettoyer)
      BoutonSigh(
          key: const Key('lit:fin-bionettoyage'),
          libelle: 'Fin de bionettoyage',
          icone: LucideIcons.sparkles,
          onPressed: () => ecrire(() => hosPatchFinBionettoyage(libelle, lit, acteur(c).nom, c.aujourdhui), 'Bionettoyage terminé — le lit est disponible.')),
    if (etat == hosLitHorsService)
      BoutonSigh(
          key: const Key('lit:remettre-en-service'),
          libelle: 'Remettre en service',
          icone: LucideIcons.wrench,
          onPressed: () => ecrire(() => hosPatchLitRemisEnService(libelle, lit, acteur(c).nom, c.aujourdhui), 'Lit remis en service — à nettoyer avant la prochaine admission.')),
    if (etat != hosLitHorsService)
      BoutonSigh(
          key: const Key('lit:hors-service'),
          libelle: 'Mettre hors service',
          icone: LucideIcons.wrench,
          variante: VarianteBouton.secondaire,
          onPressed: () {
            fermer();
            modaleFormulaire(ecran,
                titre: 'Mettre hors service — lit $libelle',
                sousTitre: 'Le lit ne recevra plus d’admission tant qu’il n’est pas remis en service.',
                taille: TailleModale.md,
                libelleOk: 'Mettre hors service',
                champs: const [ChampDef(nom: 'motif', libelle: 'Motif (maintenance, panne, travaux)', requis: true, col: ColChamp.plein)],
                valider: (v) {
                  try {
                    col.mettreAJour(
                        lit['id'],
                        hosPatchLitHorsService(libelle, ficheDuLit(c.magasin, libelle),
                            occupe: ChambresPoste.occupant(c.magasin, libelle) != null, motif: '${v['motif'] ?? ''}', agent: acteur(c).nom, maintenant: c.aujourdhui));
                  } on RefusLit catch (r) {
                    return r.message;
                  }
                  ToastsSigh.afficher(ecran, 'Lit mis hors service.', type: TypeToast.succes, detail: 'Lit $libelle');
                  return null;
                });
          }),
  ];
}

/// TRANSFÉRER UN PATIENT vers un autre lit (Direction, 06/12/2026) : seuls les lits LIBRES et DISPONIBLES sont proposés ; la règle (`hosPatchTransfertLit`) nomme tout
/// refus ; l'historique du transfert s'ajoute à l'admission ; le lit quitté devient à nettoyer. Le geste s'annule (admission et lit). Absent sans le droit d'écrire.
void transfererLit(BuildContext ecran, ContexteEcran c, Fiche adm) {
  final m = c.magasin;
  ChambresPoste.assurer(m);
  final chambres = ChambresPoste.lire(m);
  final libres = [
    for (final ch in chambres)
      for (final l in ch.lits)
        if (l != adm['lit'] && ChambresPoste.occupant(m, l) == null && hosRefusLitNonDisponible(l, ficheDuLit(m, l)) == null) (lit: l, ch: ch)
  ];
  if (libres.isEmpty) {
    ToastsSigh.afficher(ecran, 'Aucun lit libre et disponible pour un transfert.', type: TypeToast.attention, detail: 'Libérer ou nettoyer un lit au plan des lits.');
    return;
  }
  modaleFormulaire(ecran,
      titre: 'Transférer — ${adm['patient']}',
      sousTitre: 'Lit actuel : ${adm['lit']}',
      taille: TailleModale.md,
      libelleOk: 'Transférer',
      avant: const NoteSigh('Le type de chambre d’arrivée est écrit sur le séjour : la facture de sortie compte les journées au prix de la catégorie de la chambre du séjour.',
          icone: LucideIcons.info),
      champs: [
        ChampDef(nom: 'vers', libelle: 'Lit d’arrivée', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [
          for (final x in libres) OptionChamp(x.lit, '${x.lit} — ${x.ch.aile} (${hosLibelleTypeChambre(x.ch.type)})')
        ]),
        const ChampDef(nom: 'motif', libelle: 'Motif du transfert', requis: true, col: ColChamp.plein),
      ],
      valider: (v) {
        final vers = '${v['vers'] ?? ''}';
        final ch = libres.where((x) => x.lit == vers).firstOrNull?.ch;
        final Fiche patch;
        try {
          patch = hosPatchTransfertLit(adm,
              vers: vers,
              ficheVers: ficheDuLit(m, vers),
              versOccupe: ChambresPoste.occupant(m, vers) != null,
              typeChambreVers: ch?.type,
              motif: '${v['motif'] ?? ''}',
              agent: acteur(c).nom,
              maintenant: c.aujourdhui);
        } on RefusLit catch (r) {
          return r.message;
        }
        final ancien = adm['lit'];
        final annulerAdm = m.collection('admissions').mettreAJour(adm['id'], patch);
        final annulerLit = marquerLitANettoyer(c, ancien, admissionId: adm['id'], cause: 'transfert');
        m.journaliser('Transfert de lit', 'M3', 'Admission', '${adm['reference'] ?? adm['id']}', {'lit': ancien}, {'lit': vers, 'motif': v['motif']});
        ToastsSigh.afficher(ecran, 'Patient transféré au lit $vers.', type: TypeToast.succes, detail: 'Le lit $ancien est à nettoyer.', annuler: () {
          annulerLit?.call();
          annulerAdm();
        });
        return null;
      });
}

/// MAINTENANCE D'UNE CHAMBRE (Direction, 06/12/2026) : tous ses lits hors service d'un geste (motif obligatoire, refusé si un lit est occupé), ou remis en service.
/// Absents sans le droit d'écrire.
List<Widget> boutonsMaintenanceChambre(BuildContext ecran, ContexteEcran c, HosChambre ch) {
  if (!c.droit.editer) return const [];
  final m = c.magasin;
  final col = m.collection(ChambresPoste.colLits);
  final enMaintenance = ch.lits.isNotEmpty && ch.lits.every((l) => etatDuLit(m, l).code == hosLitHorsService);
  void ecrire(Map<String, Fiche> patchs, String message) {
    final annulations = <VoidCallback>[];
    for (final e in patchs.entries) {
      final lit = ficheDuLit(m, e.key);
      if (lit != null) annulations.add(col.mettreAJour(lit['id'], e.value));
    }
    ToastsSigh.afficher(ecran, message, type: TypeToast.succes, detail: 'Chambre ${ch.code} — ${patchs.length} lit(s)', annuler: () {
      for (final a in annulations.reversed) {
        a();
      }
    });
  }

  return [
    if (enMaintenance)
      BoutonIcone(
          icone: LucideIcons.wrench,
          libelle: 'Fin de maintenance de la chambre',
          onPressed: () {
            ChambresPoste.assurer(m);
            ecrire(hosPatchsChambreRemiseEnService([for (final l in ch.lits) (libelle: l, lit: ficheDuLit(m, l))], agent: acteur(c).nom, maintenant: c.aujourdhui),
                'Chambre remise en service — ses lits sont à nettoyer.');
          })
    else
      BoutonIcone(
          icone: LucideIcons.wrench,
          libelle: 'Maintenance de la chambre',
          onPressed: () => modaleFormulaire(ecran,
              titre: 'Maintenance — chambre ${ch.code}',
              sousTitre: 'Tous les lits de la chambre passent hors service.',
              taille: TailleModale.md,
              libelleOk: 'Mettre en maintenance',
              champs: const [ChampDef(nom: 'motif', libelle: 'Motif (maintenance, panne, travaux)', requis: true, col: ColChamp.plein)],
              valider: (v) {
                ChambresPoste.assurer(m);
                final Map<String, Fiche> patchs;
                try {
                  patchs = hosPatchsChambreHorsService(
                      ch.code, [for (final l in ch.lits) (libelle: l, lit: ficheDuLit(m, l), occupe: ChambresPoste.occupant(m, l) != null)],
                      motif: '${v['motif'] ?? ''}', agent: acteur(c).nom, maintenant: c.aujourdhui);
                } on RefusLit catch (r) {
                  return r.message;
                }
                ecrire(patchs, 'Chambre en maintenance.');
                return null;
              })),
  ];
}
