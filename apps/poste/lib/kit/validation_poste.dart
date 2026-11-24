import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/service_installation.dart';
import '../donnees/magasin.dart';
import '../modules/m14/commun_m14.dart' show rolesDe;
import '../sync/service_validations_deposees.dart';
import '../shell/contexte_ecran.dart';
import '../shell/gestes_ecran.dart';
import 'acteur.dart';
import 'badge.dart';
import 'bouton.dart';
import 'modale.dart';
import 'toast.dart';
import 'ton.dart';

/// LA VALIDATION D'UN RÉFÉRENTIEL AU POSTE (Direction, 07/11/2026) : le branchement du MOTEUR du domaine (`validation.dart`, fonctions pures rejouées sur les
/// vecteurs de la maquette) sur le magasin du poste. Équivalent de `K.boutonValider`, `K.badgeValidation`, `K.peutValider` et `K.remettreAValider`.
///
/// Doctrine : le domaine rend ce qu'il faut écrire ; c'est ICI que l'on écrit, journalise (RG-12) et notifie. Le rôle vient de la SESSION (`c.role`), jamais
/// de l'écran. Le geste est UNITAIRE ; la VALIDATION EN MASSE (24/11/2026, [validerEnMasse]) ne fait que le répéter ligne par ligne, sous le même rôle. Une commande interdite est ABSENTE (jamais grisée) et le moteur refait le
/// contrôle. La validation écrit le marquage et ses trois traces, rien d'autre ; toute modification d'un élément validé le remet « à valider »
/// ([remettre], appelé par l'écran qui modifie).
///
/// CONTINUITÉ DE SERVICE (Direction, 15/11/2026) : sur un FILEUL rattaché, la configuration est tenue par la mère (famille R) : le VALIDATEUR ne se voit pourtant pas refuser
/// son geste, il le DÉPOSE (`ServiceValidationsDeposees`, collection `validationsDeposees`) ; la mère l'applique sous son rôle en refaisant tous les contrôles, et personne n'a à
/// s'asseoir devant elle. Tant qu'elle n'a pas confirmé, l'élément reste « à valider » et le badge dit « transmise à la mère, en attente » — jamais « validé ». La validation
/// écrite sur la mère voyage aux fileuls avec la collection `validationsReferentiels` (famille R) ; un fileul ne l'écrit jamais, donc deux postes ne peuvent pas se contredire.
class ValidationPoste {
  ValidationPoste(this.c);
  final ContexteEcran c;

  Magasin get m => c.magasin;

  LectureValidation get lire => (nom) => m.collection(nom).toutes;

  /// Les libellés de rôle de la matrice en force (rôles renommés compris).
  Map<String, String> get libelles {
    final out = <String, String>{};
    final matrice = c.donnees?.matrice;
    for (final r in rolesDe(m)) {
      out[r.id] = r.label;
    }
    if (matrice != null) {
      for (final f in valFamilles) {
        for (final r in f.roles) {
          out.putIfAbsent(r, () => matrice.libelle(r) ?? r);
        }
      }
      out.putIfAbsent(c.role, () => matrice.libelle(c.role) ?? c.role);
    }
    return out;
  }

  /// Le poste est-il un fileul rattaché à une mère ? La configuration y est en lecture seule.
  bool get fileul => ServiceInstallation.de(m).rattache;

  /// `K.peutValider(famille)` : le rôle de la SESSION est un des rôles de la famille. Sur un fileul rattaché, le geste est déposé à la mère au lieu d'être refusé.
  bool peutValider(String famille) => valFamille(famille) != null && valPeutValider(famille, c.role, gestes: _gestes);

  /// Les gestes réservés EN FORCE (les familles se valident par un geste `valider_ref_*`), relus à chaque appel.
  DroitsGestes get _gestes => gestesEcran(c);

  /// Le geste de ce poste se DÉPOSE-t-il à la mère ? Un fileul rattaché, pour une famille dont les données voyagent de la mère.
  bool _seDepose(FamilleValidation f) => fileul && valVoyageDeLaMere(f);

  ServiceValidationsDeposees get _depots => ServiceValidationsDeposees.de(m);

  /// L'état d'attente d'un élément dont la validation est déposée (ou refusée par la mère) ; `null` si aucun dépôt n'est à dire.
  EtatDepot? etatDepot(String famille, Object? id) => _depots.etatDepot(famille, id);

  EtatValidation? etat(String famille, Object? id) => valEtatValidation(famille, '$id', lire, libelles);

  /// `K.badgeValidation` : l'état LU (jamais stocké). `null` si l'élément est inconnu de la famille.
  Widget? badge(String famille, Object? id) {
    final e = etat(famille, id);
    if (e == null) return null;
    final d = e.enAttente ? etatDepot(famille, id) : null;
    if (d != null) {
      return d.enAttente
          ? BadgeSigh('Transmise à la mère, en attente', key: Key('val:badge:$famille:$id'), ton: TonSigh.info)
          : BadgeSigh('Refusée par la mère', key: Key('val:badge:$famille:$id'), ton: TonSigh.danger);
    }
    if (e.enAttente) return BadgeSigh('À valider', key: Key('val:badge:$famille:$id'), ton: TonSigh.attention);
    final morceaux = [
      if (e.valideRole != null) e.valideRole!,
      if (e.valideLe != null) _dateCourte(e.valideLe!),
    ];
    final t = e.valideLe == null ? 'Validé' : 'Validé (${morceaux.join(', ')})';
    return BadgeSigh(t, key: Key('val:badge:$famille:$id'), ton: TonSigh.succes);
  }

  static String _dateCourte(String iso) {
    final d = DateTime.tryParse(iso.length >= 10 ? iso.substring(0, 10) : iso);
    return d == null ? iso : dateFR(d);
  }

  /// Le texte du badge en clair (colonnes triables, exports).
  String texteBadge(String famille, Object? id) {
    final e = etat(famille, id);
    if (e == null) return '';
    if (e.enAttente) {
      final d = etatDepot(famille, id);
      if (d != null) return d.enAttente ? 'Transmise à la mère, en attente' : 'Refusée par la mère';
      return 'À valider';
    }
    return e.valideLe == null ? 'Validé' : 'Validé (${[if (e.valideRole != null) e.valideRole!, _dateCourte(e.valideLe!)].join(', ')})';
  }

  /// Le geste : refus nommé, ou écriture du marquage et de ses trois traces, UNE ligne de journal (RG-12).
  VerdictValidation valider(String famille, Object? id, {String? motif}) {
    final fam = valFamille(famille);
    if (fam != null && _seDepose(fam)) {
      // Continuité de service : le validateur d'un fileul ne se voit pas refuser son geste, il le dépose ; la mère l'applique sous son rôle, tous les contrôles refaits.
      final d = _depots.deposer(famille, id, role: c.role, acteur: acteur(c).nom, motif: motif);
      if (!d.ok) return VerdictValidation.refus(d.refus!);
      return VerdictValidation.deposee(famille: famille, id: '$id', depotId: '${d.fiche!['id']}');
    }
    final r = valValiderReferentiel(famille, '$id',
        role: c.role, acteur: acteur(c).nom, maintenant: c.aujourdhui, lire: lire, libelles: libelles, fileul: fileul, motif: motif, gestes: _gestes);
    if (!r.ok) return r;
    try {
      final col = m.collection(r.collection!);
      if (r.creation != null) {
        // La maquette pose la fiche de validation sans ligne « Création » : le geste est UNE ligne « Validation ».
        col.ajouterSansJournal(r.creation!);
      } else {
        final cible = r.collection == valCollectionValidations ? 'VRF-${r.id}' : '${r.id}';
        col.mettreAJour(cible, r.patch, journaliser: false);
      }
    } on EcritureRefusee catch (e) {
      return VerdictValidation.refus(RefusValidation('ECRITURE_REFUSEE', e.motif, null));
    }
    final j = r.journal!;
    m.journaliser(j.action, j.module, j.entite, j.reference, j.avant, j.apres);
    return r;
  }

  /// `K.remettreAValider` : à appeler sur TOUT chemin qui modifie un élément. Rend le verdict ; ne fait rien si l'élément est déjà « à valider » ou inconnu.
  VerdictRemise remettre(String famille, Object? id) {
    final r = valRemettreAValider(famille, '$id', lire: lire);
    if (!r.ok || !r.remis) return r;
    try {
      final col = m.collection(r.collection!);
      final cible = r.collection == valCollectionValidations ? 'VRF-${r.id}' : '${r.id}';
      col.mettreAJour(cible, r.patch, journaliser: false);
    } on EcritureRefusee {
      return r;
    }
    final j = r.journal!;
    m.journaliser(j.action, j.module, j.entite, j.reference, j.avant, j.apres);
    return r;
  }

  // --- VALIDATION EN MASSE (Direction, 24/11/2026) ------------------------------------------------------------------------------------------
  //
  // Le MÊME geste que l'unitaire, répété par ligne : [valider] est appelé pour chaque élément à valider, avec le rôle de la SESSION, le même moteur du domaine
  // et la même ligne de journal par élément (RG-12). Un refus se nomme PAR LIGNE, rien n'est écrit pour elle, les autres sont validées ; une seconde passe ne
  // trouve plus rien à valider (idempotent). Une ligne de synthèse s'ajoute au journal. Le geste unitaire n'est pas modifié.

  /// Les cibles de [lignes] qui attendent la validation de ce profil (ni déjà validées, ni déjà transmises à la mère). Vide hors des rôles de la famille.
  List<Object?> aValiderParmi(ValidationCrud v, Iterable<Fiche> lignes) {
    if (!peutValider(v.famille)) return const [];
    final out = <Object?>[];
    for (final f in lignes) {
      final cible = v.cible == null ? f['id'] : v.cible!(f);
      if (cible == null) continue;
      final e = etat(v.famille, cible);
      if (e == null || !e.enAttente) continue;
      if (etatDepot(v.famille, cible)?.enAttente ?? false) continue;
      out.add(cible);
    }
    return out;
  }

  /// Valide chaque cible de [cibles] par le geste unitaire ; rend le bilan.
  ResultatMasse validerEnMasse(String famille, Iterable<Object?> cibles) {
    final bilan = ResultatMasse();
    for (final cible in cibles) {
      final libelle = etat(famille, cible)?.libelle ?? '$cible';
      final r = valider(famille, cible);
      if (!r.ok) {
        bilan.refuses.add(LigneRefusMasse(libelle, r.refus!));
      } else if (r.depose) {
        bilan.deposes++;
      } else {
        bilan.valides++;
      }
    }
    final fam = valFamille(famille);
    if (fam != null && (bilan.valides + bilan.deposes + bilan.refuses.length) > 0) {
      m.journaliser('Validation en masse', fam.module, fam.libelle, famille, null,
          {'validées': bilan.valides, 'transmises à la mère': bilan.deposes, 'refusées': bilan.refuses.length, 'rôle': c.role});
    }
    return bilan;
  }

  /// Le texte d'un bilan de masse (toast) et sa liste de refus (une ligne par refus : libellé, code, motif).
  static String resumeMasse(ResultatMasse b) => [
        if (b.valides > 0) '${b.valides} validé(s)',
        if (b.deposes > 0) '${b.deposes} transmis à la mère',
        if (b.refuses.isNotEmpty) '${b.refuses.length} refusé(s)',
      ].join(', ');

  /// Le bouton « Tout valider (N) » d'une liste : ABSENT hors des rôles de la famille et quand rien n'attend. [lignes] : les lignes de l'écran (actives).
  Widget? boutonMasse(BuildContext ctx, ValidationCrud v, Iterable<Fiche> lignes, {VoidCallback? apres, String? libelle, Key? key}) {
    final cibles = aValiderParmi(v, lignes);
    if (cibles.isEmpty) return null;
    return BoutonSigh(
        key: key ?? Key('val:masse:${v.famille}'),
        libelle: libelle ?? 'Tout valider (${cibles.length})',
        icone: LucideIcons.shieldCheck,
        taille: TailleBouton.sm,
        variante: VarianteBouton.secondaire,
        onPressed: () async {
          final ok = await confirmerSigh(ctx,
              titre: 'Tout valider (${cibles.length})',
              message: 'La validation atteste que chacun des ${cibles.length} éléments à valider a été vérifié par un profil habilité. Chaque validation est journalisée, '
                  'ne modifie aucune valeur ; un élément refusé est nommé et laissé « à valider », les autres sont validés.',
              libelleOk: 'Tout valider');
          if (!ok || !ctx.mounted) return;
          final b = validerEnMasse(v.famille, cibles);
          if (!ctx.mounted) return;
          apres?.call();
          afficherBilanMasse(ctx, b);
        });
  }

  /// Le bilan à l'écran : un toast, et la LISTE des lignes refusées (motif et geste de correction) quand il y en a.
  static void afficherBilanMasse(BuildContext ctx, ResultatMasse b) {
    ToastsSigh.afficher(ctx, resumeMasse(b), type: b.refuses.isEmpty ? TypeToast.succes : TypeToast.attention);
    if (b.refuses.isEmpty) return;
    afficherModale<void>(ctx,
        titre: 'Lignes refusées (${b.refuses.length})',
        sousTitre: 'Rien n’a été écrit pour ces lignes ; les autres ont été validées.',
        corps: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final l in b.refuses)
            Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('${l.libelle} — ${l.refus.motif}${l.refus.geste == null ? '' : ' (${l.refus.geste})'}', style: const TextStyle(fontSize: 14, height: 20 / 14))),
        ]),
        pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
  }

  /// Le bouton dans une liste d'actions (`...vp.boutons(...)`) : vide quand la commande est absente.
  List<Widget> boutons(BuildContext ctx, String famille, Object? id,
      {VoidCallback? apres, String libelle = 'Valider'}) {
    final b = bouton(ctx, famille, id, apres: apres, libelle: libelle);
    return b == null ? const [] : [b];
  }

  // --- Lot L1 (09/11/2026) : ENREGISTRER VALIDE pour le profil de la famille ---------------------------------------------------------------------
  //
  // Équivalents de `K.ecrireValidable`, `K.boutonValiderModale`, `K.gardeValidation` et `K.suivreValidation` de la maquette. Le domaine décide
  // (`valControlerEnregistrement`, `valMarquageEnregistrement`, `valSuivreEnregistrement`), ICI on écrit UNE fois et on journalise UNE ligne (RG-12,
  // état inclus). La valeur chiffrée corrigée par la famille demande son motif au geste (refus nommé `MOTIF_OBLIGATOIRE` sinon).

  /// Écrit une fiche d'un référentiel à valider depuis une modale : création si [avant] est nul. Rend le résultat (refus nommé, ou la fiche écrite et
  /// la fonction qui l'annule). [valeurs] est la fiche COMPLÈTE à insérer en création, le patch du formulaire en modification.
  EnregistrementValidable ecrire(ValidationCrud v, CollectionMagasin col, {Fiche? avant, required Fiche valeurs, String? motif, String prefixeId = 'ID'}) {
    final role = c.role;
    final f = valFamille(v.famille);
    if (f == null) {
      return EnregistrementValidable.refus(
          const RefusValidation('INTROUVABLE', 'Famille de référentiel inconnue.', 'Choisir une famille du registre des validations.'));
    }
    if (v.cible != null) return _ecrireSepare(v, col, avant: avant, valeurs: valeurs, motif: motif);
    final chiffres = valChiffresModifies(v.famille, avant, valeurs);
    final refus = valControlerEnregistrement(v.famille, role: role, chiffres: chiffres, motif: motif, fileul: fileul, gestes: _gestes);
    if (refus != null) return EnregistrementValidable.refus(refus);
    final modifie = avant != null && v.siChange != null ? v.siChange!(avant, {...avant, ...valeurs}) : null;
    final m = valMarquageEnregistrement(v.famille,
        role: role, acteur: acteur(c).nom, maintenant: c.aujourdhui, libelles: libelles, avant: avant, valeurs: valeurs, motif: motif, modifie: modifie, gestes: _gestes);
    final patch = {...valeurs, ...m.patch};
    try {
      if (avant != null) {
        final annuler = col.mettreAJour(avant['id'], patch, journaliser: false);
        final j = m.journal;
        this.m.journaliser(j.action, f.module, f.libelle, '${avant['id']}', j.avant, j.apres);
        return EnregistrementValidable(fiche: avant, marquage: m, annuler: annuler);
      }
      final id = '${patch['id'] ?? '$prefixeId${(col.toutes.length + 1).toString().padLeft(5, '0')}'}';
      final fiche = {...patch, 'id': id};
      col.ajouterSansJournal(fiche, enTete: true);
      final j = m.journal;
      this.m.journaliser(j.action, f.module, f.libelle, id, null, j.apres);
      return EnregistrementValidable(fiche: fiche, marquage: m, annuler: () => col.archiver(id));
    } on EcritureRefusee catch (e) {
      return EnregistrementValidable.refus(RefusValidation('ECRITURE_REFUSEE', e.motif, null));
    }
  }

  /// L'artefact validé est tenu AILLEURS que dans la fiche écrite (la valorisation lue au produit) : écriture ordinaire, puis suivi.
  EnregistrementValidable _ecrireSepare(ValidationCrud v, CollectionMagasin col, {Fiche? avant, required Fiche valeurs, String? motif}) {
    final modifie = avant != null && (v.siChange == null || v.siChange!(avant, {...avant, ...valeurs}));
    final refus = valControlerEnregistrement(v.famille,
        role: c.role, chiffres: modifie && v.siChange != null ? const ['valeur'] : const [], motif: motif, fileul: fileul, gestes: _gestes);
    if (refus != null) return EnregistrementValidable.refus(refus);
    try {
      final cibleId = avant == null ? null : v.cible!(avant);
      final annuler = avant == null ? col.inserer({'statut': 'actif', ...valeurs}).annuler : col.mettreAJour(avant['id'], valeurs);
      if (cibleId != null) suivre(v.famille, cibleId, modifie: modifie, motif: motif);
      return EnregistrementValidable(fiche: avant ?? valeurs, annuler: annuler);
    } on EcritureRefusee catch (e) {
      return EnregistrementValidable.refus(RefusValidation('ECRITURE_REFUSEE', e.motif, null));
    }
  }

  /// Le contrôle seul, AVANT un geste qui modifie un artefact tenu hors fiche (constante du code) : refus nommé (fileul), ou `null`.
  RefusValidation? garde(String famille) => valControlerEnregistrement(famille, role: c.role, fileul: fileul, gestes: _gestes);

  /// APRÈS le geste : le profil de la famille valide la pièce si elle attendait ; tout autre profil la remet « à valider » quand elle a changé.
  VerdictSuivi suivre(String famille, Object? cible, {bool? modifie, String? motif}) {
    final r = valSuivreEnregistrement(famille, '$cible',
        role: c.role, acteur: acteur(c).nom, maintenant: c.aujourdhui, lire: lire, libelles: libelles, modifie: modifie ?? true, motif: motif, fileul: fileul, gestes: _gestes);
    if (r.refus != null) return r;
    final v = r.validation;
    if (v != null) {
      try {
        final col = m.collection(v.collection!);
        if (v.creation != null) {
          col.ajouterSansJournal(v.creation!);
        } else {
          col.mettreAJour(v.collection == valCollectionValidations ? 'VRF-${v.id}' : '${v.id}', v.patch, journaliser: false);
        }
      } on EcritureRefusee {
        return r;
      }
      final j = v.journal!;
      m.journaliser(j.action, j.module, j.entite, j.reference, j.avant, j.apres);
      return r;
    }
    final rem = r.remise;
    if (rem != null && rem.remis) {
      try {
        m.collection(rem.collection!).mettreAJour(rem.collection == valCollectionValidations ? 'VRF-${rem.id}' : '${rem.id}', rem.patch, journaliser: false);
      } on EcritureRefusee {
        return r;
      }
      final j = rem.journal!;
      m.journaliser(j.action, j.module, j.entite, j.reference, j.avant, j.apres);
    }
    return r;
  }

  /// Écrit avec la demande de MOTIF quand la famille corrige une valeur chiffrée : rend `null` si l'agent renonce. Le refus d'écriture est dit en toast.
  Future<EnregistrementValidable?> enregistrer(BuildContext ctx, ValidationCrud v, CollectionMagasin col,
      {Fiche? avant, required Fiche valeurs, String prefixeId = 'ID'}) async {
    var r = ecrire(v, col, avant: avant, valeurs: valeurs, prefixeId: prefixeId);
    if (!r.ok && r.refus!.code == 'MOTIF_OBLIGATOIRE') {
      if (!ctx.mounted) return null;
      final motif = await confirmerAvecMotif(ctx, titre: 'Motif de la correction', message: r.refus!.motif, libelleOk: 'Enregistrer');
      if (motif == null || motif.trim().isEmpty || !ctx.mounted) return null;
      r = ecrire(v, col, avant: avant, valeurs: valeurs, motif: motif, prefixeId: prefixeId);
    }
    if (!r.ok) {
      if (ctx.mounted) ToastsSigh.afficher(ctx, r.refus!.motif, type: TypeToast.erreur, detail: r.refus!.geste);
      return null;
    }
    return r;
  }

  void _toastDepose(BuildContext ctx, String libelle) => ToastsSigh.afficher(ctx, 'Validation de « $libelle » transmise à la mère.',
      type: TypeToast.info, detail: 'Elle s\'applique dès que la mère la reçoit ; l\'élément reste « à valider » d\'ici là, et le poste continue de travailler.');

  /// `K.boutonValiderModale` : le choix « Valider » du pied de modale, ABSENT hors famille, pour un élément déjà validé et sur un fileul.
  /// Il valide sans enregistrer les valeurs saisies. [fermer] referme la modale ; [apres] repeint l'écran.
  Widget? boutonModale(BuildContext ctx, ValidationCrud v, Fiche existante, VoidCallback fermer, {VoidCallback? apres}) {
    final cible = v.cible == null ? existante['id'] : v.cible!(existante);
    if (cible == null) return null;
    if (!peutValider(v.famille)) return null;
    final e = etat(v.famille, cible);
    if (e == null || !e.enAttente) return null;
    if (etatDepot(v.famille, cible)?.enAttente ?? false) return null;
    return Tooltip(
        message: 'Valider « ${e.libelle} » sans modifier ses valeurs',
        child: BoutonSigh(
            key: Key('val:modale:${v.famille}:$cible'),
            libelle: v.libelle,
            icone: LucideIcons.shieldCheck,
            variante: VarianteBouton.secondaire,
            onPressed: () {
              final r = valider(v.famille, cible);
              if (!r.ok) {
                ToastsSigh.afficher(ctx, r.refus!.motif, type: TypeToast.erreur, detail: r.refus!.geste);
                return;
              }
              fermer();
              if (r.depose) {
                _toastDepose(ctx, e.libelle);
                apres?.call();
                return;
              }
              final quand = DateTime.tryParse(r.valideLe!);
              ToastsSigh.afficher(ctx, '« ${e.libelle} » validé.',
                  type: TypeToast.succes, detail: 'Le ${quand == null ? r.valideLe : dateHeure(quand.toLocal())} par ${r.validePar}.');
              apres?.call();
            }));
  }

  /// `validation: { famille, cible?, siChange? }` à l'ENREGISTREMENT d'une modification : remet l'artefact « à valider » si la configuration le demande.
  /// [avant] est la copie de la fiche prise AVANT l'écriture (la fiche du magasin est modifiée en place).
  void remettreApresModification(ValidationCrud v, Map<String, Object?> avant, Map<String, Object?> apres) {
    final cible = v.cible == null ? apres['id'] : v.cible!(apres);
    if (cible != null && (v.siChange == null || v.siChange!(avant, apres))) remettre(v.famille, cible);
  }

  /// Les boutons de validation d'une LIGNE de tableau déclaré `validation:`.
  List<Widget> boutonsDeLigne(BuildContext ctx, ValidationCrud v, Map<String, Object?> f, {VoidCallback? apres}) {
    final cible = v.cible == null ? f['id'] : v.cible!(f);
    return cible == null ? const <Widget>[] : boutons(ctx, v.famille, cible, apres: apres, libelle: v.libelle);
  }

  /// Le badge d'état et le bouton Valider d'une pièce dans une même rangée ([titre] à gauche). Vide quand ni l'un ni l'autre n'est à montrer.
  Widget bandeau(BuildContext ctx, String famille, Object? id, {String? titre, VoidCallback? apres}) {
    final b = badge(famille, id);
    final bt = bouton(ctx, famille, id, apres: apres);
    return Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        if (titre != null) Flexible(child: Text(titre, style: const TextStyle(fontSize: 14, height: 20 / 14, color: Color(0xFF475569)))),
        if (titre != null && b != null) const SizedBox(width: 8),
        if (b != null) b,
      ]),
      if (bt != null) bt,
    ]);
  }

  /// `K.boutonValider` : ABSENT hors des rôles de la famille et pour un élément déjà validé (ou inconnu). [apres] se déclenche après une validation réussie.
  Widget? bouton(BuildContext ctx, String famille, Object? id,
      {VoidCallback? apres, String libelle = 'Valider', TailleBouton taille = TailleBouton.sm, VarianteBouton variante = VarianteBouton.primaire}) {
    if (!peutValider(famille)) return null;
    final e = etat(famille, id);
    if (e == null || !e.enAttente) return null;
    if (etatDepot(famille, id)?.enAttente ?? false) return null;
    return Tooltip(
        message: 'Valider « ${e.libelle} »',
        child: BoutonSigh(
            key: Key('val:valider:$famille:$id'),
            libelle: libelle,
            icone: LucideIcons.shieldCheck,
            taille: taille,
            variante: variante,
            onPressed: () async {
              final ok = await confirmerSigh(ctx,
                  titre: 'Valider « ${e.libelle} »',
                  message: 'La validation atteste que cet élément a été vérifié par un profil habilité (${e.profil}). Elle est journalisée, '
                      'ne modifie aucune valeur, et toute modification ultérieure le remettra à valider.',
                  libelleOk: 'Valider');
              if (!ok || !ctx.mounted) return;
              final r = valider(famille, id);
              if (!r.ok) {
                ToastsSigh.afficher(ctx, r.refus!.motif, type: TypeToast.erreur, detail: r.refus!.geste);
                return;
              }
              if (r.depose) {
                _toastDepose(ctx, e.libelle);
                apres?.call();
                return;
              }
              final quand = DateTime.tryParse(r.valideLe!);
              ToastsSigh.afficher(ctx, '« ${e.libelle} » validé.',
                  type: TypeToast.succes, detail: 'Le ${quand == null ? r.valideLe : dateHeure(quand.toLocal())} par ${r.validePar}.');
              apres?.call();
            }));
  }
}

/// Une ligne refusée par la validation en masse : son libellé et le refus nommé du moteur.
class LigneRefusMasse {
  const LigneRefusMasse(this.libelle, this.refus);
  final String libelle;
  final RefusValidation refus;
}

/// Le bilan d'une validation en masse : combien validées sur la mère, combien déposées à la mère (fileul), et les lignes refusées (rien d'écrit pour elles).
class ResultatMasse {
  ResultatMasse();
  int valides = 0;
  int deposes = 0;
  final List<LigneRefusMasse> refuses = [];
}

/// `validation: { famille, cible?, siChange?, label? }` du `K.crud` de la maquette : l'élément de la ligne se valide par le geste unitaire du moteur de
/// validation commun (bouton ABSENT hors des rôles de la famille et pour un élément déjà validé), et le modifier le remet « à valider ».
class ValidationCrud {
  const ValidationCrud(this.famille, {this.cible, this.siChange, this.libelle = 'Valider'});
  final String famille;

  /// L'identifiant de l'artefact validé pour cette fiche (défaut : son `id`) ; `null` : la fiche n'est pas un artefact à valider.
  final Object? Function(Map<String, Object?>)? cible;

  /// Ne remet « à valider » que si la modification change vraiment l'artefact : `siChange(avant, apres)`.
  final bool Function(Map<String, Object?> avant, Map<String, Object?> apres)? siChange;
  final String libelle;
}

/// Ce qu'un enregistrement validable rend : un refus nommé, ou la fiche écrite, la fonction qui l'annule et le marquage appliqué.
class EnregistrementValidable {
  const EnregistrementValidable({required this.fiche, this.marquage, required this.annuler}) : refus = null;
  const EnregistrementValidable.refus(RefusValidation r)
      : refus = r,
        fiche = const {},
        marquage = null,
        annuler = _rien;
  final RefusValidation? refus;
  bool get ok => refus == null;
  final Fiche fiche;
  final VerdictEnregistrement? marquage;
  final VoidCallback annuler;
}

void _rien() {}
