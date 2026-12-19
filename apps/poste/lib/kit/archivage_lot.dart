import 'package:flutter/material.dart';

import '../donnees/magasin.dart';
import '../shell/contexte_ecran.dart';
import 'modale.dart';
import 'toast.dart';

typedef LigneArchivage = Map<String, Object?>;

/// Un refus d'archivage NOMMÉ (CLAUDE.md, principe 2) : `code` stable, `motif` dit à l'écran, `geste` qui débloque.
class RefusArchivage {
  const RefusArchivage({required this.code, required this.motif, required this.geste});
  final String code;
  final String motif;
  final String geste;
  @override
  String toString() => '$code · $motif — $geste';
}

/// L'ARCHIVAGE EN LOT d'un tableau (Direction, constat du 03/12/2026 : « le bouton rouge Archiver ne s'affiche pas dans toutes les tables quand on sélectionne une ligne »).
/// Un écran qui sait archiver une ligne (RG-14 : archivage LOGIQUE, annulable depuis la Corbeille, jamais de suppression physique) le déclare ici ; le tableau commun
/// pose alors, dans sa barre de sélection, la commande rouge « Archiver » — ABSENTE (jamais grisée) sans le droit. Un seul chemin d'archivage : [refuser] porte la garde que
/// l'écran applique déjà à l'archivage d'UNE ligne (chambre occupée, type de pièce utilisé, agent affecté…) et [archiver] la même écriture que la commande de ligne.
class ArchivageLot {
  const ArchivageLot({
    this.collection,
    required this.droit,
    this.refuser,
    this.archiver,
    this.fiche,
    this.entite = 'enregistrement',
    this.libelle = 'Archiver',
    this.entiteP,
  });

  /// La collection dont les fiches s'archivent. Absente pour un registre dont l'archivage passe par un moteur (une affectation versionnée) : [archiver] est alors obligatoire et la ligne est sa propre « fiche ».
  final CollectionMagasin? collection;

  /// Le droit d'archiver (`droit.annuler`, hors registre en lecture seule) : faux, la commande est absente et les cases ne sont pas imposées.
  final bool droit;

  /// La garde de l'archivage unitaire de l'écran : `null` si la fiche s'archive, sinon le refus nommé.
  final RefusArchivage? Function(Fiche)? refuser;

  /// L'écriture d'archivage d'UNE fiche avec le motif saisi (rend l'annulation, ou `null` si elle n'en a pas) ; défaut : [CollectionMagasin.archiver]. Elle peut lever [RefusArchivageLigne] ou [EcritureRefusee].
  final VoidCallback? Function(Fiche, String motif)? archiver;

  /// La fiche de la collection qui correspond à une ligne du tableau (défaut : par `id`). `null` : la ligne n'est pas archivable ici.
  final Fiche? Function(LigneArchivage)? fiche;
  final String entite;

  /// Le libellé de la commande (« Archiver » ; un écran qui dit « Retirer » le garde).
  final String libelle;
  final String? entiteP;
}

/// Le refus d'un moteur au moment d'écrire (la garde n'a rien vu avant).
class RefusArchivageLigne implements Exception {
  const RefusArchivageLigne(this.refus);
  final RefusArchivage refus;
  @override
  String toString() => '$refus';
}

/// L'écriture d'archivage « avec motif » des registres qui gardent le motif sur la fiche (`_motifArchivage`, relu par la Corbeille) : le même geste que la fiche en tiroir.
VoidCallback? Function(Fiche, String) effetArchivageAvecMotif(CollectionMagasin col) => (f, motif) {
      col.mettreAJour(f['id'], {'_motifArchivage': motif});
      return col.archiver(f['id']);
    };

/// Le bilan d'un archivage en lot : de quoi le dire (et le tester).
class BilanArchivageLot {
  const BilanArchivageLot({required this.archivees, required this.refus, this.annule = false});
  final List<Fiche> archivees;
  final List<({String ligne, RefusArchivage refus})> refus;
  final bool annule;
}

String _libelleLigne(Map<String, Object?> f) => '${f['numero'] ?? f['code'] ?? f['libelle'] ?? f['nom'] ?? f['nomComplet'] ?? f['id']}';

/// Archive les [lignes] cochées : refus nommés AVANT toute écriture, UNE confirmation avec motif, puis le bilan dit (« n archivée(s) », « m refusée(s) : lesquelles et pourquoi »).
Future<BilanArchivageLot> archiverEnLot(BuildContext ctx, ArchivageLot a, List<LigneArchivage> lignes) async {
  final aArchiver = <Fiche>[];
  final refus = <({String ligne, RefusArchivage refus})>[];
  for (final l in lignes) {
    final f = a.fiche != null ? a.fiche!(l) : (a.collection != null ? a.collection!.parId(l['id']) : l);
    if (f == null) {
      refus.add((
        ligne: _libelleLigne(l),
        refus: const RefusArchivage(code: 'FICHE_INTROUVABLE', motif: 'La fiche n’existe plus.', geste: 'Actualisez la liste.')
      ));
      continue;
    }
    if (CollectionMagasin.estArchivee(f)) continue;
    final r = a.refuser?.call(f);
    if (r != null) {
      refus.add((ligne: _libelleLigne(f), refus: r));
    } else {
      aArchiver.add(f);
    }
  }
  String detailRefus() => refus.map((r) => '« ${r.ligne} » : ${r.refus}').join('\n');
  if (aArchiver.isEmpty) {
    if (refus.isNotEmpty && ctx.mounted) {
      ToastsSigh.afficher(ctx, refus.length == 1 ? 'Archivage refusé.' : '${refus.length} lignes refusées, rien n’a été archivé.',
          type: TypeToast.erreur, detail: detailRefus());
    }
    return BilanArchivageLot(archivees: const [], refus: refus);
  }
  final n = aArchiver.length;
  final motif = await confirmerAvecMotif(ctx,
      titre: n == 1 ? 'Archiver cet enregistrement ?' : 'Archiver $n enregistrements ?',
      message: 'Archivage logique : les données restent consultables dans l’onglet « Archivés » (ou la Corbeille) et l’opération est annulable.'
          '${refus.isEmpty ? '' : ' ${refus.length} ligne(s) ne seront pas archivées (voir le détail après confirmation).'}',
      libelleOk: 'Archiver',
      dangereux: true);
  if (motif == null || !ctx.mounted) return BilanArchivageLot(archivees: const [], refus: refus, annule: true);
  final faites = <Fiche>[];
  final annulations = <VoidCallback>[];
  for (final f in aArchiver) {
    try {
      final u = a.archiver != null ? a.archiver!(f, motif) : a.collection!.archiver(f['id']);
      if (u != null) annulations.add(u);
      faites.add(f);
    } on RefusArchivageLigne catch (e) {
      refus.add((ligne: _libelleLigne(f), refus: e.refus));
    } on EcritureRefusee catch (e) {
      refus.add((ligne: _libelleLigne(f), refus: RefusArchivage(code: 'ECRITURE_REFUSEE', motif: e.motif, geste: 'Levez la restriction (exercice clos, verrou) puis recommencez.')));
    }
  }
  if (faites.isNotEmpty) {
    final c = ContexteEcran.maybeOf(ctx);
    final col = a.collection;
    if (col != null) c?.magasin.journaliser('Motif d’archivage', col.module, col.entite ?? col.nom, _libelleLigne(faites.first), null, {'motif': motif, 'lot': faites.length});
    ToastsSigh.afficher(ctx, faites.length == 1 ? 'Enregistrement archivé.' : '${faites.length} enregistrement(s) archivé(s).', type: TypeToast.succes, annuler: annulations.isEmpty ? null : () {
      for (final u in annulations) {
        u();
      }
    }, messageAnnulation: 'Archivage annulé.');
  }
  if (refus.isNotEmpty && ctx.mounted) {
    ToastsSigh.afficher(ctx, refus.length == 1 ? '1 ligne n’a pas été archivée.' : '${refus.length} lignes n’ont pas été archivées.', type: TypeToast.attention, detail: detailRefus());
  }
  return BilanArchivageLot(archivees: faites, refus: refus);
}
