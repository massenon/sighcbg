import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show IdentiteClinique, daTexteRappel;

import '../core/config_poste.dart';
import '../core/identite_poste.dart';
import '../core/jetons_shell.dart';
import '../sync/etat_sync.dart';
import 'centre_notifications.dart';
import 'logo_clinique.dart';
import 'menus_barre.dart' show initialesDe;
import 'modal_synchronisation.dart' show iconeVoyant;

/// Sous ces largeurs (pixels logiques), la recherche ne montre que sa loupe et le profil que son avatar : loupe + texte + « Ctrl K », avatar + nom + chevron n'y tiennent pas.
const double _largeurRechercheComplete = 80;

/// ESSAI PILOTÉ DU 25/11/2026 (« Rechercher un p… », « Administrateu… » tronqués pendant la synchronisation) : l'invite de la recherche n'est jamais coupée. La phrase entière
/// quand elle tient (mesurée dans la police de la barre), sinon sa forme courte « Rechercher… ».
const String inviteRechercheLongue = 'Rechercher un patient, un produit, un employé, un écran…';
const String inviteRechercheCourte = 'Rechercher…';
const TextStyle _styleInvite = TextStyle(color: JetonsShell.navy200, fontSize: 14);

/// L'invite pour une case de recherche de [largeur] (intérieur de la case) : loupe (16), écart (8), « Ctrl K » (environ 44) déduits.
String inviteRecherche(double largeur, {TextStyle style = _styleInvite}) {
  final p = TextPainter(text: TextSpan(text: inviteRechercheLongue, style: style), textDirection: TextDirection.ltr, maxLines: 1)..layout();
  final tient = p.width <= largeur - 16 - 8 - 48;
  p.dispose();
  return tient ? inviteRechercheLongue : inviteRechercheCourte;
}

/// Sous cette largeur de BARRE (téléphone), le profil ne garde que son avatar ; au-dessus, le nom et le rôle gardent leur place (jamais rognés par la pastille).
const double largeurBarreCompacte = 900;

/// Sous cette largeur de barre, « Actions » ne garde que son icône (infobulle « Actions rapides ») et la marque se resserre : la place va à la recherche et au profil.
const double largeurBarreEtroite = 1440;

/// La largeur maximale du nom et du rôle dans le bloc du profil.
const double largeurNomProfil = 160;

/// Barre supérieure de la maquette (`#app-topbar`, 56 px, fond navy-950) : marque, recherche globale (Ctrl K), Actions, plein écran, pastille d'état,
/// cloche, profil. Même ordre, mêmes gabarits. Chaque bouton AGIT : la barre ne décide de rien, elle appelle ce que la coque lui donne (recherche,
/// actions rapides, plein écran, centre de notifications, menu du profil). Un bouton sans geste branché est ABSENT de l'arbre de gestes, jamais un décor.
class BarreSuperieure extends StatelessWidget {
  const BarreSuperieure(
      {super.key,
      required this.config,
      required this.etatSync,
      required this.nomRole,
      this.nomAgent,
      this.surAccueil,
      this.nombreAlertes = 0,
      this.centre,
      this.surRecherche,
      this.surActions,
      this.surPleinEcran,
      this.pleinEcran,
      this.surNotifications,
      this.surProfil,
      this.surSynchro,
      this.installation,
      this.surInstallation,
      this.selecteurExercice,
      this.decisionsMere,
      this.boutonCaisse,
      this.demandesAcces,
      this.surDemandesAcces});
  final ConfigPoste config;
  final SourceEtatSync etatSync;
  final String nomRole;

  /// Le nom de l'agent connecté (session nominative) ; à défaut, le nom du poste.
  final String? nomAgent;
  final VoidCallback? surAccueil;

  /// Compte de la cloche quand aucun [centre] n'est branché (compat.).
  final int nombreAlertes;

  /// Le moteur de notifications : le badge de la cloche en est le compte RÉEL des alertes non acquittées, routées pour ce rôle.
  final CentreNotifications? centre;
  final VoidCallback? surRecherche, surActions, surPleinEcran, surNotifications, surProfil;

  /// L'icône de synchronisation, à côté de la cloche : ouvre la fenêtre « Synchronisation ». Absente : l'icône n'est pas posée.
  final VoidCallback? surSynchro;

  /// L'assistant de première installation : tant qu'il est en cours, une pastille « Configurations à faire » rouvre sa modale (administrateur seulement).
  final ValueListenable<bool>? installation;
  final VoidCallback? surInstallation;

  /// Le sélecteur d'exercice, posé SEULEMENT sur les écrans qui ont une notion d'année (règle `cpcAExercice`).
  final Widget? selecteurExercice;

  /// AI (16/11/2026) : la pastille « N décisions en attente de la mère » (validations, demandes de prix, demandes d'import), absente à zéro.
  final Widget? decisionsMere;

  /// Le bouton « Ouvrir la caisse » / « Clôturer la caisse » (Direction, 30/11/2026), posé par la coque aux profils qui tiennent une caisse.
  final Widget? boutonCaisse;

  /// Le nombre de demandes d'accès en attente (poste mère, 24/11/2026) : un bouton (icône et pastille) ouvre l'écran « Demandes d'accès ». La coque ne le pose qu'à qui détient le
  /// geste « Gérer l'appairage » ; il est absent quand aucune demande n'attend (une commande interdite ou sans objet est absente, pas grisée).
  final ValueListenable<int>? demandesAcces;
  final VoidCallback? surDemandesAcces;

  /// L'état réel du plein écran (suit F11 et la sortie par le système) ; absent = fenêtre.
  final ValueListenable<bool>? pleinEcran;

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('barre-superieure'),
        height: 56,
        color: JetonsShell.navy950,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: LayoutBuilder(builder: (_, cs) => _rangee(cs.maxWidth)),
      );

  /// La rangée de la barre pour une largeur donnée. La RECHERCHE prend la place qui reste (jusqu'à 448 px) ; le PROFIL garde sa largeur naturelle (nom et rôle entiers, jusqu'à
  /// [largeurNomProfil]) ; la PASTILLE est bornée ([largeurMaxPastilleSync]) et dit le reste dans son infobulle.
  Widget _rangee(double largeur) {
    final nom = nomAgent ?? config.nomPoste;
    final compacte = largeur < largeurBarreCompacte;
    final etroite = largeur < largeurBarreEtroite;
    return Row(children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: compacte ? 60 : (etroite ? 220 : 270)),
          child: InkWell(
            key: const Key('barre-marque'),
            onTap: surAccueil,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Row(children: [
                // Pastille blanche du logo. Le logo Baguidi, presque carré (315 × 324), se loge en `contain` sans étirement ;
                // la pastille garde sa largeur pour que le logo reste LISIBLE (décision du dépôt : plus grand que le h-9 de la maquette).
                Container(
                  key: const Key('barre-logo'),
                  width: 52,
                  height: 36,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                  child: const LogoClinique(largeur: 46, hauteur: 32),
                ),
                // Largeur d'un téléphone : le logo seul (le nom de la clinique reste au tableau de bord).
                if (!compacte) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    // Le nom court de la clinique, lu de l'identité en vigueur (jamais écrit en dur).
                    ValueListenableBuilder<int>(
                        valueListenable: versionIdentite,
                        builder: (_, __, ___) => Text(IdentiteClinique.nomCourt,
                            key: const Key('barre-nom-clinique'),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, height: 1.2))),
                    Text(config.estMere ? 'SIGH — poste mère' : 'SIGH — Gestion hospitalière',
                        overflow: TextOverflow.ellipsis, style: const TextStyle(color: JetonsShell.navy300, fontSize: 11, height: 1.2)),
                  ]),
                ),
                ],
              ]),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            // 448 px (maquette) ; sur un grand écran, la place qui reste permet la phrase entière de l'invite (essai du 25/11/2026).
            constraints: BoxConstraints(maxWidth: largeur >= 1700 ? 500 : 448),
            child: Semantics(
              button: true,
              label: 'Recherche globale',
              child: InkWell(
                key: const Key('recherche-globale'),
                onTap: surRecherche,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                      color: const Color(0x1AFFFFFF), border: Border.all(color: const Color(0x26FFFFFF)), borderRadius: BorderRadius.circular(8)),
                  // À la largeur d'un téléphone (barre chargée : synchronisation, demandes d'accès), la place manque : la loupe seule reste, la recherche s'ouvre toujours d'un geste.
                  child: LayoutBuilder(
                    builder: (ctx, cs) => cs.maxWidth < _largeurRechercheComplete
                        ? const Align(alignment: Alignment.centerLeft, child: Icon(LucideIcons.search, size: 16, color: JetonsShell.navy200))
                        : Row(children: [
                            const Icon(LucideIcons.search, size: 16, color: JetonsShell.navy200),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(inviteRecherche(cs.maxWidth, style: DefaultTextStyle.of(ctx).style.merge(_styleInvite)),
                                    key: const Key('recherche-invite'),
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                    style: _styleInvite)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(border: Border.all(color: const Color(0x33FFFFFF)), borderRadius: BorderRadius.circular(4)),
                              child: const Text('Ctrl K', style: TextStyle(color: JetonsShell.navy200, fontSize: 10, fontWeight: FontWeight.w500)),
                            ),
                          ]),
                  ),
                ),
              ),
            ),
          ),
        )),
        const SizedBox(width: 8),
        if (selecteurExercice != null) selecteurExercice!,
        _Outil(cle: 'barre-actions', icone: LucideIcons.zap, libelle: etroite ? null : 'Actions', info: 'Actions rapides', surTap: surActions),
        if (pleinEcran != null)
          ValueListenableBuilder<bool>(
              valueListenable: pleinEcran!,
              builder: (_, on, __) => _Outil(
                  cle: 'barre-plein-ecran',
                  icone: on ? LucideIcons.minimize : LucideIcons.maximize,
                  info: on ? 'Quitter le plein écran (Échap)' : 'Plein écran (F11)',
                  surTap: surPleinEcran))
        else
          _Outil(cle: 'barre-plein-ecran', icone: LucideIcons.maximize, info: 'Plein écran (F11)', surTap: surPleinEcran),
        const SizedBox(width: 6),
        if (installation != null)
          ValueListenableBuilder<bool>(
              valueListenable: installation!,
              builder: (_, on, __) => on
                  ? Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _Outil(cle: 'barre-installation', icone: LucideIcons.listChecks, info: 'Configurations à faire avant l’utilisation', surTap: surInstallation))
                  : const SizedBox.shrink()),
        if (boutonCaisse != null) boutonCaisse!,
        if (decisionsMere != null) decisionsMere!,
        if (demandesAcces != null && surDemandesAcces != null)
          ValueListenableBuilder<int>(
              valueListenable: demandesAcces!,
              builder: (_, n, __) => n <= 0 ? const SizedBox.shrink() : _BoutonDemandesAcces(nombre: n, surTap: surDemandesAcces)),
        PastilleSync(source: etatSync),
        const SizedBox(width: 6),
        if (surSynchro != null) _IconeSynchro(source: etatSync, surTap: surSynchro),
        _Cloche(centre: centre, repli: nombreAlertes, surTap: surNotifications),
        const SizedBox(width: 8),
        Tooltip(
          message: 'Profil utilisateur',
          child: InkWell(
            key: const Key('barre-profil'),
            onTap: surProfil,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
              // Trop étroit pour le nom, le rôle et le chevron (téléphone) : l'avatar seul, le menu du profil s'ouvre toujours.
              child: compacte
                  ? CircleAvatar(
                      radius: 17,
                      backgroundColor: JetonsShell.navy700,
                      child: Text(initialesDe(nom), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)))
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      CircleAvatar(
                          radius: 17,
                          backgroundColor: JetonsShell.navy700,
                          child: Text(initialesDe(nom), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700))),
                      const SizedBox(width: 8),
                      // Le nom et le rôle gardent leur largeur naturelle (jusqu'à [largeurNomProfil]) : la pastille ne les rogne plus (essai du 25/11/2026).
                      ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: largeurNomProfil),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(nom,
                                key: const Key('nom-courant'),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600, height: 1.2)),
                            Text(nomRole,
                                key: const Key('role-courant'),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: JetonsShell.navy300, fontSize: 10.5, height: 1.2)),
                          ])),
                      const SizedBox(width: 4),
                      const Icon(LucideIcons.chevronDown, size: 14, color: JetonsShell.navy300),
                    ]),
            ),
          ),
        ),
      ]);
  }
}

/// L'ICÔNE DE SYNCHRONISATION (Direction, 24/11/2026) : sa couleur et son point disent l'état en un coup d'œil (à jour, envoi en cours, échec, hors ligne), son libellé l'énonce aux lecteurs d'écran ;
/// un clic (ou Entrée, ou Espace) ouvre la fenêtre « Synchronisation ». Elle lit l'état de la liaison, elle n'en décide pas.
class _IconeSynchro extends StatelessWidget {
  const _IconeSynchro({required this.source, required this.surTap});
  final SourceEtatSync source;
  final VoidCallback? surTap;

  Color _couleur(VoyantSync v) => switch (v) {
        VoyantSync.aJour => JetonsShell.success400,
        VoyantSync.envoi => JetonsShell.info400,
        VoyantSync.echec => JetonsShell.danger400,
        VoyantSync.retard => JetonsShell.warning400,
        VoyantSync.horsLigne => JetonsShell.warning400,
        VoyantSync.autonome => JetonsShell.navy200,
        VoyantSync.premierEchange => JetonsShell.slate300,
      };

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<EtatSync>(
        valueListenable: source,
        builder: (_, e, __) {
          final v = voyantDe(e);
          final info = 'Synchronisation : ${libelleVoyant(v)}';
          return Stack(clipBehavior: Clip.none, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Tooltip(
                message: info,
                child: Semantics(
                  button: true,
                  label: info,
                  excludeSemantics: true,
                  onTap: surTap,
                  child: InkWell(
                    key: const Key('barre-synchro'),
                    onTap: surTap,
                    borderRadius: BorderRadius.circular(8),
                    hoverColor: const Color(0x1AFFFFFF),
                    child: Container(
                        height: 36,
                        constraints: const BoxConstraints(minWidth: 36),
                        alignment: Alignment.center,
                        child: Icon(v == VoyantSync.aJour || v == VoyantSync.autonome ? LucideIcons.refreshCw : iconeVoyant(v), size: 20, color: _couleur(v))),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 4,
              top: 4,
              child: IgnorePointer(
                child: Container(
                    key: Key('synchro-point-${v.name}'),
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(color: _couleur(v), shape: BoxShape.circle, border: Border.all(color: JetonsShell.navy950, width: 1.5))),
              ),
            ),
          ]);
        },
      );
}

/// La cloche : le badge est le compte RÉEL des alertes non acquittées routées pour le rôle (jamais un chiffre écrit en dur : un badge qui compte ce qu'on ne
/// compte pas est pire qu'un badge absent). Il se met à jour à chaque écriture d'une collection que le moteur lit.
class _Cloche extends StatelessWidget {
  const _Cloche({required this.centre, required this.repli, required this.surTap});
  final CentreNotifications? centre;
  final int repli;
  final VoidCallback? surTap;

  @override
  Widget build(BuildContext context) {
    Widget corps(int n) => Stack(clipBehavior: Clip.none, children: [
          _Outil(
              cle: 'barre-cloche',
              icone: LucideIcons.bell,
              info: n > 0 ? '$n alerte(s) en attente' : 'Notifications : aucune alerte en attente',
              surTap: surTap),
          if (n > 0)
            Positioned(
              right: 2,
              top: 2,
              child: IgnorePointer(
                child: Container(
                    key: const Key('cloche-badge'),
                    constraints: const BoxConstraints(minWidth: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(color: JetonsShell.danger500, borderRadius: BorderRadius.circular(8)),
                    child: Text(n > 99 ? '99+' : '$n',
                        textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700))),
              ),
            ),
        ]);
    final c = centre;
    if (c == null) return corps(repli);
    return ListenableBuilder(listenable: c, builder: (_, __) => corps(c.enAttente().length));
  }
}

/// Le bouton des DEMANDES D'ACCÈS EN ATTENTE (poste mère) : l'icône et la pastille du nombre ; il ouvre l'écran « Demandes d'accès ».
class _BoutonDemandesAcces extends StatelessWidget {
  const _BoutonDemandesAcces({required this.nombre, required this.surTap});
  final int nombre;
  final VoidCallback? surTap;

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        _Outil(cle: 'barre-demandes-acces', icone: LucideIcons.userPlus, info: daTexteRappel(nombre), surTap: surTap),
        Positioned(
          right: 2,
          top: 2,
          child: IgnorePointer(
            child: Container(
                key: const Key('demandes-acces-badge'),
                constraints: const BoxConstraints(minWidth: 16),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(color: JetonsShell.warning500, borderRadius: BorderRadius.circular(8)),
                child: Text(nombre > 99 ? '99+' : '$nombre',
                    textAlign: TextAlign.center, style: const TextStyle(color: JetonsShell.navy950, fontSize: 10, fontWeight: FontWeight.w700))),
          ),
        ),
      ]);
}

class _Outil extends StatelessWidget {
  const _Outil({required this.cle, required this.icone, required this.surTap, this.libelle, this.info});
  final String cle;
  final IconData icone;
  final String? libelle;
  final String? info;
  final VoidCallback? surTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Tooltip(
          message: info ?? libelle ?? '',
          child: Semantics(
            button: true,
            label: info ?? libelle,
            excludeSemantics: true,
            onTap: surTap,
            child: InkWell(
              key: Key(cle),
              onTap: surTap,
              borderRadius: BorderRadius.circular(8),
              hoverColor: const Color(0x1AFFFFFF),
              child: Container(
                height: 36,
                constraints: const BoxConstraints(minWidth: 36),
                padding: EdgeInsets.symmetric(horizontal: libelle == null ? 0 : 12),
                child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icone, size: libelle == null ? 20 : 16, color: JetonsShell.navy100),
                  if (libelle != null) ...[const SizedBox(width: 8), Text(libelle!, style: const TextStyle(color: JetonsShell.navy100, fontSize: 14))],
                ]),
              ),
            ),
          ),
        ),
      );
}


/// Le bouton de caisse de la barre : une pastille avec cadenas et libellé ; ambre quand la caisse est fermée (à ouvrir), claire quand elle est ouverte (à clôturer).
class BoutonCaisseBarre extends StatelessWidget {
  const BoutonCaisseBarre({super.key, required this.ouverte, required this.surTap});
  final bool ouverte;
  final VoidCallback surTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Tooltip(
          message: ouverte ? 'Clôturer ma caisse' : 'Ouvrir ma caisse',
          child: InkWell(
            key: const Key('barre-caisse'),
            borderRadius: BorderRadius.circular(8),
            onTap: surTap,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                  color: ouverte ? Colors.white.withValues(alpha: 0.08) : JetonsShell.warning500,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: ouverte ? JetonsShell.navy200 : JetonsShell.warning500)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(ouverte ? LucideIcons.lock : LucideIcons.lockOpen, size: 16, color: ouverte ? Colors.white : JetonsShell.navy950),
                const SizedBox(width: 8),
                Text(ouverte ? 'Clôturer la caisse' : 'Ouvrir la caisse',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ouverte ? Colors.white : JetonsShell.navy950)),
              ]),
            ),
          ),
        ),
      );
}
