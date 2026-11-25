import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import '../../mere/client_mere.dart';

/// Ce que la console de la mère affecte à un TÉLÉPHONE en émettant son code d'appairage (E1600) : un nom, un profil et, pour un soignant, sa
/// fonction. La fonction est FIXÉE par ce code : le téléphone la reçoit de la mère, ne peut ni la déclarer ni la changer, et la mère la relit dans sa
/// table à chaque dépôt. Un autre rôle exige un nouveau code (donc un nouvel appairage).
typedef AffectationMobile = ({String etiquette, String profil, String? fonction, String? service, UtilisateurAppairable? utilisateur, int? validiteMinutes});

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

/// Ce que la console demande pour appairer un POSTE (24/11/2026) : un nom, l'UTILISATEUR SYSTÈME auquel le code est attribué (son rôle est le profil du poste), ou « poste
/// partagé » avec un profil choisi ; et la durée de validité (facultative : sinon le réglage de la clinique).
typedef AffectationPoste = ({String etiquette, String? profil, UtilisateurAppairable? utilisateur, int? validiteMinutes});

/// La valeur du champ « Utilisateur système » qui désigne un poste PARTAGÉ (aucun utilisateur attribué).
const String valeurPostePartage = '__partage__';

/// Le champ « Utilisateur système » : les comptes actifs, avec leur rôle, sans appairage actif (règle du domaine `appUtilisateursAppairables`).
ChampDef champUtilisateurSysteme(List<UtilisateurAppairable> utilisateurs, {bool partage = true}) => ChampDef(
      nom: 'utilisateur',
      libelle: 'Utilisateur système',
      type: TypeChamp.select,
      requis: true,
      col: ColChamp.plein,
      // Aucun choix d'office quand des comptes existent : l'administrateur désigne l'utilisateur (un code ne s'attribue pas par défaut au premier de la liste).
      sansPreselection: utilisateurs.isNotEmpty,
      options: [
        for (final u in utilisateurs) OptionChamp(u.id, u.libelle),
        OptionChamp(valeurPostePartage, partage ? 'Poste partagé : aucun utilisateur attribué' : 'Aucun utilisateur attribué'),
      ],
      // Texte d'aide retiré (Direction, 25/11/2026, images 172 et 175) : purement explicatif.
    );

/// Le champ « Durée de validité » : facultatif, borné par la définition du réglage de la clinique (jamais un nombre écrit dans l'écran).
ChampDef champValiditeCode() {
  final d = definitionDeParametre(cleValiditeCodeAppairage);
  return ChampDef(
    nom: 'validite',
    libelle: 'Durée de validité du code (minutes)',
    type: TypeChamp.nombre,
    col: ColChamp.plein,
    valider: (v, _) => appRefusValidite(v)?.motif,
    aide: 'Facultatif : vide, la durée réglée de la clinique s’applique. Entier de ${d?.min?.toInt() ?? '?'} à ${d?.max?.toInt() ?? '?'} minutes.',
  );
}

int? _minutes(Object? v) => v == null || '$v'.trim().isEmpty ? null : num.tryParse('$v'.trim())?.toInt();

Future<AffectationPoste?> demanderAffectationPoste(BuildContext context, {MatriceDroits? matrice, List<UtilisateurAppairable> utilisateurs = const []}) async {
  final profils = profilsDePoste(matrice);
  final ctl = ControleurFormulaire([
    const ChampDef(nom: 'etiquette', libelle: 'Nom du poste (ex. Caisse 2, Accueil)', requis: true, col: ColChamp.plein),
    champUtilisateurSysteme(utilisateurs),
    ChampDef(
      nom: 'profil',
      libelle: 'Profil du poste partagé',
      type: TypeChamp.select,
      col: ColChamp.plein,
      condition: (controle: 'utilisateur', quand: const [valeurPostePartage]),
      options: [
        const OptionChamp('', 'Aucun profil (poste non borné)'),
        for (final p in profils) OptionChamp(p.id, p.archive ? '${p.libelle} (archivé)' : p.libelle),
      ],
      // Texte d'aide retiré (Direction, 25/11/2026, image 176).
    ),
    champValiditeCode(),
  ]);
  final v = await afficherModale<Map<String, Object?>>(context,
      titre: 'Appairer un poste',
      taille: TailleModale.sm,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('mra-generer'),
                libelle: 'Générer le code',
                onPressed: () {
                  final r = ctl.valider();
                  if (r != null) Navigator.of(context, rootNavigator: true).pop(r);
                }),
          ]);
  if (v == null) return null;
  final uid = '${v['utilisateur'] ?? ''}';
  final u = utilisateurs.where((x) => x.id == uid).firstOrNull;
  final p = u != null ? u.role : '${v['profil'] ?? ''}';
  return (etiquette: '${v['etiquette']}'.trim(), profil: p.isEmpty ? null : p, utilisateur: u, validiteMinutes: _minutes(v['validite']));
}

/// Le corps d'attribution envoyé à la mère avec un code (ou une modification) : l'utilisateur et son libellé, la durée choisie, l'auteur du geste.
Map<String, Object?> corpsAttribution({UtilisateurAppairable? utilisateur, bool effacer = false, int? validiteMinutes, String? par}) => {
      if (utilisateur != null) ...{'utilisateur': utilisateur.id, 'utilisateur_libelle': utilisateur.libelle},
      if (utilisateur == null && effacer) 'utilisateur': '',
      if (validiteMinutes != null) 'validite_min': validiteMinutes,
      if (par != null && par.isNotEmpty) 'par': par,
    };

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

/// LE REFUS D'ÉMISSION D'UN CODE, DIT À L'ÉCRAN (essai piloté du 24/11/2026) : une fenêtre qui reste ouverte (pas un message éphémère), avec le CODE du refus, son motif et le
/// geste. Avant, un échec de déclaration au relais ne laissait qu'une ligne « Code annulé » au tableau, sans explication visible à l'émission.
Future<void> afficherRefusEmissionCode(BuildContext context, Object e, {bool mobile = true}) {
  final code = e is ErreurMere ? e.code : (e is TimeoutException || e is SocketException ? 'mere_injoignable' : 'erreur');
  return afficherModale<void>(context,
      titre: mobile ? 'Le code du téléphone n’a pas été émis' : 'Le code n’a pas été émis',
      taille: TailleModale.sm,
      corps: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        NoteSigh(phraseRefusAppairage(e), key: const Key('mra:refus-code'), ton: TonSigh.danger, icone: LucideIcons.triangleAlert),
        const SizedBox(height: 8),
        Text('Code du refus : $code', key: const Key('mra:refus-code-nom'), style: const TextStyle(fontSize: 12, color: Colors.black54)),
        if (code == 'relais_injoignable' || code == 'relais_refuse_code')
          const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Aucun téléphone ne peut utiliser ce code : il figure au tableau comme « Code annulé », avec ce motif.', style: TextStyle(fontSize: 12, color: Colors.black54))),
      ]),
      pied: (fermer) => [BoutonSigh(key: const Key('mra:refus-code-fermer'), libelle: 'Fermer', onPressed: fermer)]);
}

/// Le refus d'un service manquant, tel que la console l'écrit sous le champ : motif, geste et code (`SERVICE_REQUIS`, celui de la mère à `POST /admin/code-mobile`).
String get motifServiceRequis => '${mobRefusServiceRequis.motif} ${mobRefusServiceRequis.geste}. (${mobRefusServiceRequis.code})';

/// Demande à l'administrateur le nom, le profil et (pour un soignant) la fonction du téléphone à appairer. `null` : annulé.
Future<AffectationMobile?> demanderAffectationMobile(BuildContext context,
    {String titre = 'Appairer un mobile', String libelleOk = 'Générer le code', List<UtilisateurAppairable>? utilisateurs}) async {
  final ctl = ControleurFormulaire([
    const ChampDef(nom: 'etiquette', libelle: 'Nom de l’appareil (ex. Réception, Dr Yoro)', requis: true, col: ColChamp.plein),
    if (utilisateurs != null) champUtilisateurSysteme(utilisateurs, partage: false),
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
      // Texte d'aide retiré (Direction, 25/11/2026, image 174).
    ),
    ChampDef(
      nom: 'fonctionDirection',
      libelle: 'Rôle de la Direction sur le téléphone',
      type: TypeChamp.select,
      requis: true,
      col: ColChamp.plein,
      condition: (controle: 'profil', quand: const [mobProfilDirection]),
      options: [for (final f in mobFonctionsDirection) OptionChamp(f, mobLibelleFonctionDirection(f))],
      // Texte d'aide retiré (25/11/2026) : de même nature que ceux des images 172 à 176, purement explicatif.
    ),
    ChampDef(
      nom: 'service',
      libelle: 'Service du soignant (aile) pour « Mon service »',
      type: TypeChamp.select,
      col: ColChamp.plein,
      condition: (controle: 'profil', quand: const ['soignant']),
      // ESSAI PILOTÉ DU 25/11/2026 : OBLIGATOIRE quand la fonction ouvre « Mon service » (règle du domaine `mobServiceRequis`, dérivée des écrans du profil) ; marqué « * » à l'écran.
      requisSi: (v) => mobServiceRequis('${v['profil'] ?? ''}', '${v['fonction'] ?? ''}'),
      options: [const OptionChamp('', 'Aucun service (pas de « Mon service »)'), for (final s in hosServicesDeSoins()) OptionChamp(s, s)],
      // Texte d'aide retiré (Direction, 25/11/2026, image 173).
    ),
    if (utilisateurs != null) champValiditeCode(),
  ]);
  final v = await afficherModale<Map<String, Object?>>(context,
      titre: titre,
      taille: TailleModale.sm,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('mra-generer-mobile'),
                libelle: libelleOk,
                onPressed: () {
                  final r = ctl.valider();
                  // Le service manquant d'un soignant se NOMME (code, motif, geste), jamais un « champ obligatoire » muet : c'est le refus que la mère rendrait.
                  if (r == null && ctl.erreurs.containsKey('service') && '${ctl['service'] ?? ''}'.isEmpty) ctl.refuser('service', motifServiceRequis);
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
    utilisateur: utilisateurs?.where((x) => x.id == '${v['utilisateur'] ?? ''}').firstOrNull,
    validiteMinutes: _minutes(v['validite']),
  );
}

/// MODIFIER une ligne du tableau des appareils (24/11/2026) : le nom, l'utilisateur système attribué et, pour un POSTE, le profil (le rôle de l'utilisateur choisi, ou le profil
/// d'un poste partagé). Un code en attente se modifie tant qu'il n'est pas utilisé ; un appareil appairé reçoit sa nouvelle attribution à son prochain échange (profil daté).
typedef ModificationAppairage = ({String etiquette, UtilisateurAppairable? utilisateur, bool partage, String? profil});

Future<ModificationAppairage?> demanderModificationAppairage(BuildContext context,
    {required String titre,
    required String etiquette,
    required bool poste,
    UtilisateurAppairable? actuel,
    String? profilActuel,
    MatriceDroits? matrice,
    List<UtilisateurAppairable> utilisateurs = const []}) async {
  final liste = [if (actuel != null) actuel, ...utilisateurs.where((u) => u.id != actuel?.id)];
  final profils = profilsDePoste(matrice);
  final ctl = ControleurFormulaire([
    const ChampDef(nom: 'etiquette', libelle: 'Nom de l’appareil', requis: true, col: ColChamp.plein),
    champUtilisateurSysteme(liste, partage: poste),
    if (poste)
      ChampDef(
        nom: 'profil',
        libelle: 'Profil du poste partagé',
        type: TypeChamp.select,
        col: ColChamp.plein,
        condition: (controle: 'utilisateur', quand: const [valeurPostePartage]),
        options: [
          const OptionChamp('', 'Aucun profil (poste non borné)'),
          for (final p in profils) OptionChamp(p.id, p.archive ? '${p.libelle} (archivé)' : p.libelle),
        ],
      ),
  ], {
    'etiquette': etiquette,
    'utilisateur': actuel?.id ?? valeurPostePartage,
    'profil': profilActuel ?? '',
  });
  final v = await afficherModale<Map<String, Object?>>(context,
      titre: titre,
      taille: TailleModale.sm,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('mra-enregistrer'),
                libelle: 'Enregistrer',
                onPressed: () {
                  final r = ctl.valider();
                  if (r != null) Navigator.of(context, rootNavigator: true).pop(r);
                }),
          ]);
  if (v == null) return null;
  final uid = '${v['utilisateur'] ?? ''}';
  final u = liste.where((x) => x.id == uid).firstOrNull;
  final partage = uid == valeurPostePartage;
  final p = u != null ? u.role : '${v['profil'] ?? ''}';
  return (etiquette: '${v['etiquette']}'.trim(), utilisateur: u, partage: partage, profil: p.isEmpty ? null : p);
}

/// Le MOTIF obligatoire d'une révocation ou d'une annulation (écrit au journal d'appairage). `null` : annulé.
Future<String?> demanderMotifAppairage(BuildContext context, {required String titre, required String message, required String libelleOk}) async {
  final ctl = ControleurFormulaire([
    ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, requis: true, col: ColChamp.plein, valider: (v, _) => appRefusMotif('${v ?? ''}')?.motif),
  ]);
  final v = await afficherModale<Map<String, Object?>>(context,
      titre: titre,
      taille: TailleModale.sm,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(message), const SizedBox(height: 12), FormulaireSigh(controleur: ctl)]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('mra-motif-ok'),
                libelle: libelleOk,
                variante: VarianteBouton.danger,
                onPressed: () {
                  final r = ctl.valider();
                  if (r != null) Navigator.of(context, rootNavigator: true).pop(r);
                }),
          ]);
  return v == null ? null : '${v['motif']}'.trim();
}
