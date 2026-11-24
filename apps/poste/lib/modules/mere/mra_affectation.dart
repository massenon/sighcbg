import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import '../../mere/client_mere.dart';

/// Ce que la console de la mère affecte à un TÉLÉPHONE en émettant son code d'appairage (E1600) : un nom, un profil et, pour un soignant, sa
/// fonction. La fonction est FIXÉE par ce code : le téléphone la reçoit de la mère, ne peut ni la déclarer ni la changer, et la mère la relit dans sa
/// table à chaque dépôt. Un autre rôle exige un nouveau code (donc un nouvel appairage).
typedef AffectationMobile = ({String etiquette, String profil, String? fonction, String? service});

/// Le libellé d'un profil de mobile, tel que la console l'affiche.
String libelleProfilMobile(String? profil) => switch (profil) {
      'soignant' => 'Soignant',
      'reception' => 'Réception de secours',
      mobProfilDirection => mobLibelleProfilDirection,
      _ => 'Aucun',
    };

/// « Soignant, Médecin » / « Réception de secours » / « Aucune » : la colonne « Fonction » des appareils.
String libelleFonctionMobile(String? profil, String? fonction) {
  // Un mobile appairé AVANT la fixation de la fonction n'a pas de profil dans la table de la mère : sa fonction n'est pas fixée et la mère refuse ses pièces.
  if (profil == null) return 'Non fixée';
  if (profil == 'reception') return 'Aucune';
  if (fonction == null || fonction.isEmpty) return 'Non fixée';
  return profil == mobProfilDirection ? mobLibelleFonctionDirection(fonction) : mobLibelleFonction(fonction);
}

/// Un profil proposé à l'appairage d'un POSTE : un rôle de la matrice.
typedef ProfilPoste = ({String id, String libelle, bool archive});

/// Les profils proposés à l'appairage d'un POSTE (24/11/2026) : les rôles de la matrice EN FORCE (RBAC), lus, jamais écrits dans l'écran. Un rôle archivé y figure, dit tel :
/// il ne s'appaire pas tant qu'il n'est pas rouvert (RG-14).
List<ProfilPoste> profilsDePoste(MatriceDroits? m) =>
    m == null ? const [] : [for (final r in m.roles) if (m.libelle(r) != null) (id: r, libelle: m.libelle(r)!, archive: m.estArchive(r))];

/// Le libellé d'un profil de poste (le rôle de la matrice), ou « Aucun » (poste non borné).
String libelleProfilPoste(MatriceDroits? m, String? profil) {
  if (profil == null || profil.isEmpty) return 'Aucune';
  return m?.libelle(profil) ?? profil;
}

/// Ce que la console demande pour appairer un POSTE : un nom et un profil (facultatif : sans profil, le poste n'est pas borné).
typedef AffectationPoste = ({String etiquette, String? profil});

Future<AffectationPoste?> demanderAffectationPoste(BuildContext context, {MatriceDroits? matrice}) async {
  final profils = profilsDePoste(matrice);
  final ctl = ControleurFormulaire([
    const ChampDef(nom: 'etiquette', libelle: 'Nom de l’appareil (ex. Réception, Dr Yoro)', requis: true, col: ColChamp.plein),
    ChampDef(
      nom: 'profil',
      libelle: 'Profil du poste',
      type: TypeChamp.select,
      col: ColChamp.plein,
      options: [
        const OptionChamp('', 'Aucun profil (poste non borné)'),
        for (final p in profils) OptionChamp(p.id, p.archive ? '${p.libelle} (archivé)' : p.libelle),
      ],
      aide: 'Le profil est fixé par ce code : ce poste n’ouvre que les écrans que la matrice des droits accorde à ce rôle (ceux de l’agent connecté, bornés par ce profil). Liste lue de la matrice des droits.',
    ),
  ]);
  final v = await afficherModale<Map<String, Object?>>(context,
      titre: 'Appairer un poste',
      taille: TailleModale.sm,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Générer le code',
                onPressed: () {
                  final r = ctl.valider();
                  if (r != null) Navigator.of(context, rootNavigator: true).pop(r);
                }),
          ]);
  if (v == null) return null;
  final p = '${v['profil'] ?? ''}';
  return (etiquette: '${v['etiquette']}'.trim(), profil: p.isEmpty ? null : p);
}

/// Le refus d'un rôle archivé, posé AVANT d'appeler la mère : « profil archivé », avec le geste. `null` : le profil est appairable.
String? refusProfilArchive(MatriceDroits? m, String? profil) {
  if (profil == null || profil.isEmpty || m == null || !m.estArchive(profil)) return null;
  return 'Le rôle « ${m.libelle(profil) ?? profil} » est archivé dans la matrice des droits : un poste ne peut pas être appairé à ce profil. Rouvrir le rôle (Rôles et droits), puis générer le code.';
}

/// Le refus d'un appairage, DIT EN FRANÇAIS à l'écran de la mère (code expiré, déjà utilisé, appareil déjà appairé, relais injoignable…) : le motif de la mère et son geste ; une panne de
/// réseau vers le service local est dite comme telle.
String phraseRefusAppairage(Object e) {
  if (e is ErreurMere) {
    final base = switch (e.code) {
      'code_expire' => 'Ce code a expiré : générer un nouveau code.',
      'code_utilise' => 'Ce code a déjà servi (il ne sert qu’une fois) : générer un nouveau code.',
      'code_invalide' => 'Code d’appairage inconnu : le vérifier ou générer un nouveau code.',
      'appareil_deja_appaire' => 'Cet appareil est déjà appairé : le révoquer, puis l’appairer avec un nouveau code.',
      'admin_requis' => 'Accès administrateur requis : le secret de la mère de ce poste est refusé.',
      _ => e.motif.isEmpty ? e.code : e.motif,
    };
    return e.geste.isEmpty ? base : '$base ${e.geste}.';
  }
  if (e is TimeoutException || e is SocketException || '$e'.contains('ClientException')) {
    return 'Le service de la mère ne répond pas : vérifier qu’il est démarré sur ce poste, puis réessayer.';
  }
  return '$e';
}

/// Demande à l'administrateur le nom, le profil et (pour un soignant) la fonction du téléphone à appairer. `null` : annulé.
Future<AffectationMobile?> demanderAffectationMobile(BuildContext context, {String titre = 'Appairer un mobile', String libelleOk = 'Générer le code'}) async {
  final ctl = ControleurFormulaire([
    const ChampDef(nom: 'etiquette', libelle: 'Nom de l’appareil (ex. Réception, Dr Yoro)', requis: true, col: ColChamp.plein),
    const ChampDef(
      nom: 'profil',
      libelle: 'Profil du téléphone',
      type: TypeChamp.select,
      requis: true,
      col: ColChamp.plein,
      options: [OptionChamp('soignant', 'Soignant'), OptionChamp('reception', 'Réception de secours'), OptionChamp(mobProfilDirection, mobLibelleProfilDirection)],
    ),
    ChampDef(
      nom: 'fonction',
      libelle: 'Fonction du soignant',
      type: TypeChamp.select,
      requis: true,
      col: ColChamp.plein,
      condition: (controle: 'profil', quand: const ['soignant']),
      options: [for (final f in mobFonctions) OptionChamp(f, mobLibelleFonction(f))],
      aide: 'La fonction est fixée par ce code. Le téléphone ne peut ni la choisir ni la changer : un autre rôle exige un nouveau code.',
    ),
    ChampDef(
      nom: 'fonctionDirection',
      libelle: 'Rôle de la Direction sur le téléphone',
      type: TypeChamp.select,
      requis: true,
      col: ColChamp.plein,
      condition: (controle: 'profil', quand: const [mobProfilDirection]),
      options: [for (final f in mobFonctionsDirection) OptionChamp(f, mobLibelleFonctionDirection(f))],
      aide: 'Le téléphone CONSULTE le tableau de bord, le pilotage et les validations (indicateurs sans aucun nom de patient, reçus de la mère par le canal chiffré) ; il ne valide rien. Rôles qui détiennent le droit « Consulter le tableau de bord et les validations sur un téléphone » ; fixé par ce code.',
    ),
    ChampDef(
      nom: 'service',
      libelle: 'Service du soignant (aile) pour « Mon service »',
      type: TypeChamp.select,
      col: ColChamp.plein,
      condition: (controle: 'profil', quand: const ['soignant']),
      options: [const OptionChamp('', 'Aucun service (pas de « Mon service »)'), for (final s in hosServicesDeSoins()) OptionChamp(s, s)],
      aide: 'Le service est fixé par ce code : le téléphone ne reçoit QUE les patients de ce service (aile du plan des chambres) et ne peut ni le choisir ni le changer.',
    ),
  ]);
  final v = await afficherModale<Map<String, Object?>>(context,
      titre: titre,
      taille: TailleModale.sm,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: libelleOk,
                onPressed: () {
                  final r = ctl.valider();
                  if (r != null) Navigator.of(context, rootNavigator: true).pop(r);
                }),
          ]);
  if (v == null) return null;
  final profil = '${v['profil']}';
  return (
    etiquette: '${v['etiquette']}'.trim(),
    profil: profil,
    fonction: profil == 'soignant' ? '${v['fonction']}' : (profil == mobProfilDirection ? '${v['fonctionDirection']}' : null),
    service: profil == 'soignant' && '${v['service'] ?? ''}'.isNotEmpty ? '${v['service']}' : null,
  );
}
