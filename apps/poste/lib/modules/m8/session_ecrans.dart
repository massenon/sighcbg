import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/session_caisse_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'commun.dart';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LE VERROU : tant qu'aucune session n'est OUVERTE, la facturation et l'encaissement n'ont AUCUNE commande
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Enveloppe d'un écran de facturation ou d'encaissement (Direction de Baguidi, 23/11/2026, caisse par sessions) : sans session OUVERTE à son nom et à son poste, le caissier ne voit AUCUNE commande
/// (absentes, pas grisées) : le refus nommé `SESSION_CAISSE_REQUISE`, et, s'il détient le geste « Tenir sa caisse », la commande « Ouvrir ma caisse ». L'écran suit la collection des sessions :
/// l'ouverture le déverrouille aussitôt.
class GardeSessionCaisse extends StatelessWidget {
  const GardeSessionCaisse({super.key, required this.enfant});
  final Widget Function(BuildContext) enfant;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: c.magasin.collection(colSessionsCaisse),
        builder: (ctx, _) {
          final verrou = SessionCaissePoste.verrou(c.magasin);
          if (verrou == null) return enfant(ctx);
          final peut = gestesEcran(c).peut(c.role, gesteCaisseSession);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            NoteSigh('${verrou.code} : ${verrou.motif}${peut ? '' : ' Votre rôle ne détient pas le geste réservé « Tenir sa caisse » : demander l’ouverture d’une session à un caissier habilité.'}',
                key: const Key('caisse:verrouillee'), ton: TonSigh.attention, icone: LucideIcons.lock),
            if (peut) ...[
              const SizedBox(height: 12),
              Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    BoutonSigh(key: const Key('caisse:ouvrir'), libelle: 'Ouvrir ma caisse', icone: LucideIcons.lockOpen, onPressed: () => afficherOuvertureCaisse(ctx)),
                    // BK 7 : un encaissement urgent n'est jamais bloqué : ouverture rapide, fond 0, motif obligatoire.
                    BoutonSigh(key: const Key('caisse:ouvrir-rapide'), libelle: 'Ouverture rapide (urgence)', icone: LucideIcons.zap, variante: VarianteBouton.secondaire, onPressed: () => afficherOuvertureRapide(ctx)),
                  ])),
            ],
          ]);
        });
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LE BILLETAGE (saisie des coupures lues du référentiel)
// ---------------------------------------------------------------------------------------------------------------------------------------------

ControleurFormulaire _formBilletage(List<Coupure> coupures, {bool avecMotif = false, String libelleMotif = 'Motif de l’écart'}) => ControleurFormulaire([
      for (final cp in coupures) ChampDef(nom: cp.id, libelle: cp.libelle, type: TypeChamp.nombre, col: ColChamp.tiers),
      if (avecMotif) ChampDef(nom: 'motif', libelle: libelleMotif, type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ], {
      for (final cp in coupures) cp.id: '',
    });

Map<String, Object?> _billetageSaisi(ControleurFormulaire f, List<Coupure> coupures) => {
      for (final cp in coupures)
        if ('${f[cp.id]}'.trim().isNotEmpty) cp.id: '${f[cp.id]}'.trim(),
    };

num _total(ControleurFormulaire f, List<Coupure> coupures) {
  final r = totalBilletage(_billetageSaisi(f, coupures), coupures);
  return r.ok ? r.total : 0;
}

/// OUVRIR MA CAISSE : le billetage du fond de caisse reporté, comparé au montant attendu (clôture précédente du poste ou fond fixe réglé) ; l'écart est dit dès la validation. Avec le réglage
/// « plusieurs sessions par guichet », le tiroir (identifiant propre à la session) se saisit ici.
void afficherOuvertureCaisse(BuildContext ctx) {
  final c = ContexteEcran.of(ctx);
  final coupures = SessionCaissePoste.coupures(c.magasin);
  final plusieurs = SessionCaissePoste.plusieursParGuichet(c.magasin, c.aujourdhui);
  final attendu = montantAttenduOuverture(c.magasin.collection(colSessionsCaisse).toutes, poste: c.magasin.poste, fondFixe: SessionCaissePoste.fondFixe(c.magasin, c.aujourdhui));
  final form = ControleurFormulaire([
    if (plusieurs) const ChampDef(nom: 'tiroir', libelle: 'Tiroir (identifiant propre à cette session)', col: ColChamp.plein, aide: 'Un tiroir = une session : obligatoire quand le guichet porte déjà une session.'),
    for (final cp in coupures) ChampDef(nom: cp.id, libelle: cp.libelle, type: TypeChamp.nombre, col: ColChamp.tiers),
    const ChampDef(nom: 'motif', libelle: 'Motif de l’écart d’ouverture (facultatif)', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
  ], {for (final cp in coupures) cp.id: ''});
  final aTraiter = RemboursementsAttendus.de(c);
  afficherModale<void>(ctx,
      titre: 'Ouvrir ma caisse',
      sousTitre: 'Déclarer le fond de caisse reporté (espèces laissées au tiroir), par coupure',
      taille: TailleModale.lg,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        NoteSigh(
            attendu.montant == null
                ? 'Aucune clôture précédente à ce poste et aucun fond fixe réglé : rien à comparer.'
                : 'Fond de caisse reporté attendu : ${money(attendu.montant)} (${attendu.source == 'fond_fixe' ? 'fond fixe réglé' : 'montant compté à la dernière clôture de ce poste'})${attendu.aConfirmer ? ' — À CONFIRMER : la clôture précédente n’est pas encore validée par la DAF ou le comptable.' : '.'}',
            key: const Key('ouverture:attendu'),
            ton: attendu.aConfirmer ? TonSigh.attention : TonSigh.info),
        if (aTraiter.nombre > 0) ...[
          const SizedBox(height: 8),
          NoteSigh('Remboursements à effectuer : ${nombre(aTraiter.nombre)} bon(s) validé(s) pour ${money(aTraiter.montant)}.', key: const Key('ouverture:remboursements'), ton: TonSigh.attention, icone: LucideIcons.handCoins),
        ],
        const SizedBox(height: 12),
        FormulaireSigh(controleur: form),
        const SizedBox(height: 8),
        ListenableBuilder(
            listenable: form,
            builder: (_, __) {
              final t = _total(form, coupures);
              final ecart = attendu.montant == null ? null : t - attendu.montant!;
              return Text('Fond de caisse reporté déclaré : ${money(t)}${ecart == null || t == 0 ? '' : ecart == 0 ? ' — conforme au montant attendu.' : ' — écart de ${money(ecart)} avec le montant attendu.'}',
                  key: const Key('ouverture:total'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: JetonsShell.slate800));
            }),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('ouverture:valider'),
                libelle: 'Ouvrir la session',
                icone: LucideIcons.lockOpen,
                onPressed: () {
                  final r = SessionCaissePoste.ouvrir(c.magasin,
                      role: c.role, billetage: _billetageSaisi(form, coupures), maintenant: c.magasin.horloge(), motifEcart: '${form['motif'] ?? ''}', tiroir: plusieurs ? '${form['tiroir'] ?? ''}'.trim() : '');
                  if (!r.ok) {
                    ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, 'Session ${r.fiche!['numero']} ouverte.', type: TypeToast.succes, detail: 'Fond de caisse reporté ${money(r.fiche!['montantOuverture'])}.');
                  for (final a in r.alertes) {
                    ToastsSigh.afficher(ctx, '${a.code} : ${a.motif}', type: TypeToast.attention, detail: a.geste, duree: const Duration(seconds: 12));
                  }
                }),
          ]);
}

/// OUVERTURE RAPIDE (BK 7) : fond 0, motif obligatoire, pour ne jamais bloquer un encaissement urgent ; le fond de caisse reporté se déclare ensuite au comptable.
void afficherOuvertureRapide(BuildContext ctx) {
  final c = ContexteEcran.of(ctx);
  final plusieurs = SessionCaissePoste.plusieursParGuichet(c.magasin, c.aujourdhui);
  final form = ControleurFormulaire([
    if (plusieurs) const ChampDef(nom: 'tiroir', libelle: 'Tiroir (identifiant propre à cette session)', col: ColChamp.plein),
    const ChampDef(nom: 'motif', libelle: 'Motif de l’ouverture rapide', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein, requis: true, aide: 'Pourquoi l’encaissement ne pouvait pas attendre le comptage du tiroir.'),
  ], {});
  afficherModale<void>(ctx,
      titre: 'Ouverture rapide',
      sousTitre: 'Fond de caisse reporté déclaré à 0 FCFA : à compter dès que possible',
      corps: FormulaireSigh(controleur: form),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('ouverture-rapide:valider'),
                libelle: 'Ouvrir maintenant',
                icone: LucideIcons.zap,
                onPressed: () {
                  final v = form.valider();
                  if (v == null) return;
                  final r = SessionCaissePoste.ouvrir(c.magasin,
                      role: c.role, billetage: const {}, maintenant: c.magasin.horloge(), rapide: true, motifRapide: '${v['motif']}', tiroir: plusieurs ? '${v['tiroir'] ?? ''}'.trim() : '');
                  if (!r.ok) {
                    ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, 'Session ${r.fiche!['numero']} ouverte (ouverture rapide).', type: TypeToast.succes, detail: 'Fond de caisse reporté à déclarer dès que possible.');
                }),
          ]);
}

/// CLÔTURER MA CAISSE : le comptage par billetage, le théorique, l'écart (motif obligatoire s'il n'est pas nul).
void afficherClotureCaisse(BuildContext ctx, Fiche session) {
  final c = ContexteEcran.of(ctx);
  final coupures = SessionCaissePoste.coupures(c.magasin);
  final form = _formBilletage(coupures, avecMotif: true);
  final theorique = totauxSession(session,
          versements: c.magasin.collection(colVersements).toutes, mouvements: c.magasin.collection(colMouvementsCaisse).toutes, typesFiches: c.magasin.collection(colTypesVersement).toutes)
      .theorique;
  afficherModale<void>(ctx,
      titre: 'Clôturer ma caisse',
      sousTitre: 'Session ${session['numero']} : compter le tiroir, par coupure',
      taille: TailleModale.lg,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        FormulaireSigh(controleur: form),
        const SizedBox(height: 8),
        ListenableBuilder(
            listenable: form,
            builder: (_, __) {
              final t = _total(form, coupures);
              final ecart = t - theorique;
              return Text('Compté ${money(t)} ; théorique ${money(theorique)} ; écart ${ecart == 0 ? '0' : money(ecart)}.',
                  key: const Key('cloture:total'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ecart == 0 ? JetonsShell.slate800 : const Color(0xFFB45309)));
            }),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('cloture:valider'),
                libelle: 'Clôturer la session',
                icone: LucideIcons.lock,
                onPressed: () {
                  final r = SessionCaissePoste.cloturer(c.magasin, session, role: c.role, billetage: _billetageSaisi(form, coupures), maintenant: c.magasin.horloge(), motifEcart: '${form['motif'] ?? ''}');
                  if (!r.ok) {
                    ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, 'Session ${session['numero']} clôturée : en attente de validation.', type: TypeToast.succes,
                      detail: 'Écart ${money(r.fiche!['ecart'])}${n(r.fiche!['ecart']) == 0 ? '' : ' : il repose au compte d’attente jusqu’à sa qualification par le comptable'}. Vous ne validez pas votre propre clôture.');
                  imprimerBrouillard(ctx, r.fiche!);
                }),
          ]);
}

/// Les remboursements à effectuer, vus de l'ouverture : le nombre de bons validés non soldés et leur reste.
class RemboursementsAttendus {
  const RemboursementsAttendus(this.nombre, this.montant);
  final int nombre;
  final num montant;
  static RemboursementsAttendus de(ContexteEcran c) {
    final l = remboursementsAEffectuer(c.magasin.collection(colBonsRetour).toutes, c.magasin.collection(colMouvementsCaisse).toutes);
    return RemboursementsAttendus(l.length, l.fold<num>(0, (a, e) => a + e.reste));
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LE BROUILLARD DE CAISSE (impression)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le brouillard de caisse d'une session : par mode de paiement et par catégorie, avec le comptage et l'écart.
void imprimerBrouillard(BuildContext ctx, Fiche session) {
  final c = ContexteEcran.of(ctx);
  final b = brouillardDeSession(session,
      versements: c.magasin.collection(colVersements).toutes, factures: c.magasin.collection('factures').toutes, typesFiches: c.magasin.collection(colTypesVersement).toutes);
  final lignes = <Map<String, Object?>>[
    for (final mode in b.modes)
      {'mode': mode, for (final k in b.categories) k: b.cellules[mode]?[k] ?? 0, 'total': b.totalMode(mode)}
  ];
  final t = totauxSession(session,
      versements: c.magasin.collection(colVersements).toutes, mouvements: c.magasin.collection(colMouvementsCaisse).toutes, typesFiches: c.magasin.collection(colTypesVersement).toutes);
  final termine = session['montantReel'] != null;
  afficherApercu(
      ctx,
      PieceA4(
        titre: 'Brouillard de caisse',
        sousTitre: 'Session ${session['numero']} — ${session['utilisateurNom'] ?? session['utilisateur']}',
        reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
        utilisateur: acteur(c).nom,
        edite: c.aujourdhui,
        cartouche: [
          ('Poste', '${session['poste'] ?? '—'}'),
          ('Ouverte le', '${session['ouvreLe'] ?? '—'}'),
          ('Fermée le', '${session['fermeLe'] ?? 'session en cours'}'),
          ('Fond de caisse reporté', money(session['montantOuverture'])),
          ('Théorique espèces', money(termine ? session['montantTheorique'] : t.theorique)),
          ('Compté', termine ? money(session['montantReel']) : '—'),
          ('Écart', termine ? money(session['ecart']) : '—'),
          ('Statut', '${session['statut']}'),
        ],
        blocs: [
          BlocTableau(
              TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Mode de paiement', valeur: (r) => r['mode']),
                for (final k in b.categories) ColonneEtat(libelle: libellesCategoriesBrouillard[k] ?? k, valeur: (r) => m(r[k]), droite: true, somme: (r) => n(r[k])),
                ColonneEtat(libelle: 'Total', valeur: (r) => m(r['total']), droite: true, somme: (r) => n(r['total'])),
              ], lignes: lignes),
              titre: 'Encaissements par mode et par catégorie (contre-passations déduites)'),
          BlocTexte('Espèces : fond ${money(t.ouverture)} + encaissé ${money(t.encaissementsEspeces)} − contre-passations ${money(t.contrepassationsEspeces)} − remboursements ${money(t.remboursementsEspeces)} + alimentations ${money(t.alimentations)} = ${money(t.theorique)}.'),
          if ('${session['motifEcart'] ?? ''}'.isNotEmpty) BlocTexte('Motif de l’écart : ${session['motifEcart']}', italique: true),
        ],
        signatures: [
          Signature('Le Caissier', nom: '${session['utilisateurNom'] ?? session['utilisateur']}'),
          const Signature('Le Comptable', qualite: PaiQualite.comptable),
        ],
      ));
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'ÉCRAN « SESSIONS DE CAISSE » (m8-sessions-caisse)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// `m8-sessions-caisse` — « Sessions de caisse » (Direction de Baguidi, 23/11/2026) : ouvrir et clôturer sa caisse (billetage), voir les sessions, imprimer le brouillard, VALIDER une clôture
/// (geste réservé `caisse_valider_cloture`). Sans le geste « Tenir sa caisse », les commandes d'ouverture et de clôture sont absentes ; sans le geste de validation, « Valider » l'est aussi.
class EcranSessionsCaisse extends StatelessWidget with EcranMaquette {
  const EcranSessionsCaisse({super.key});

  @override
  String get titre => 'Sessions de caisse';

  @override
  String get description => 'Ouvrir et clôturer sa caisse par billetage, voir le brouillard par mode et par catégorie, valider les clôtures.';

  @override
  String get regle =>
      'Le caissier ouvre sa session en déclarant le fond de caisse reporté par coupure ; le système le compare au montant compté à la dernière clôture du poste (ou au fond fixe réglé) et signale l’écart ; si la clôture précédente n’est pas encore validée, le fond attendu est « à confirmer » (l’ouverture n’est jamais bloquée). Une seule session ouverte par agent et par guichet (plusieurs par guichet seulement si le réglage de clinique le permet, chaque session avec son tiroir) ; sans session, la facturation, l’encaissement et la vente de la pharmacie sont verrouillés ; l’ouverture rapide (fond 0, motif) ne bloque jamais un encaissement urgent. À la clôture, le caissier clôture SEUL : le théorique est le fond plus les encaissements espèces plus les trop-perçus conservés moins les remboursements plus les alimentations ; un écart se motive et repose au compte d’attente. La validation par la DAF ou le comptable vient après, jamais par l’agent de la session ; le comptable qualifie l’écart (manquant en charge, excédent en produit) par une écriture de régularisation datée et motivée, sans réécrire la session.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection(colSessionsCaisse);
    return ListenableBuilder(
        listenable: Listenable.merge([col, c.magasin.collection(colVersements), c.magasin.collection(colMouvementsCaisse), c.magasin.collection(colBonsRetour)]),
        builder: (ctx, _) {
          final g = gestesEcran(c);
          final peutTenir = g.peut(c.role, gesteCaisseSession);
          final peutValider = g.peut(c.role, gesteCaisseValiderCloture);
          final peutQualifier = g.peut(c.role, gesteCaisseQualifierEcart);
          final mvts = c.magasin.collection(colMouvementsCaisse).toutes;
          final ouverte = SessionCaissePoste.ouverte(c.magasin);
          final liq = SessionCaissePoste.liquidite(c.magasin, c.aujourdhui);
          final sessions = [...col.actives]..sort((a, b) => '${b['ouvreLe']}'.compareTo('${a['ouvreLe']}'));
          final enAttente = sessions.where((s) => s['statut'] == statutSessionEnAttente).length;
          final ecartsAQualifier_ = ecartsAQualifier(sessions, mvts).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (ouverte == null)
              NoteSigh('Aucune session ouverte à votre nom : la facturation et l’encaissement sont verrouillés.', key: const Key('sessions:aucune'), ton: TonSigh.attention, icone: LucideIcons.lock)
            else
              CarteSigh(
                  titre: 'Ma session ${ouverte['numero']}',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    DescListeSigh([
                      ('Poste', ouverte['poste']),
                      ('Ouverte le', ouverte['ouvreLe']),
                      ('Fond de caisse reporté', money(ouverte['montantOuverture'])),
                      if ('${ouverte['tiroir'] ?? ''}'.isNotEmpty) ('Tiroir', ouverte['tiroir']),
                      if (ouverte['ouvertureRapide'] == true) ('Ouverture rapide', ouverte['motifOuvertureRapide']),
                      ('Montant attendu', ouverte['montantAttenduOuverture'] == null ? 'Aucun terme de comparaison' : '${money(ouverte['montantAttenduOuverture'])}${ouverte['attenduAConfirmer'] == true ? ' (à confirmer : clôture précédente non validée)' : ''}'),
                      ('Écart à l’ouverture', ouverte['ecartOuverture'] == null ? '—' : money(ouverte['ecartOuverture'])),
                      ('Espèces théoriques', money(liq.especes)),
                    ]),
                    if (liq.alerte != null) ...[
                      const SizedBox(height: 8),
                      NoteSigh('${liq.alerte!.code} : ${liq.alerte!.motif}', key: const Key('sessions:liquidite'), ton: TonSigh.attention, icone: LucideIcons.triangleAlert),
                    ],
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (peutTenir) BoutonSigh(key: const Key('sessions:cloturer'), libelle: 'Clôturer ma caisse', icone: LucideIcons.lock, onPressed: () => afficherClotureCaisse(ctx, ouverte)),
                      BoutonSigh(libelle: 'Brouillard de caisse', variante: VarianteBouton.secondaire, icone: LucideIcons.printer, onPressed: () => imprimerBrouillard(ctx, ouverte)),
                    ]),
                  ])),
            if (ouverte == null && peutTenir) ...[
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerLeft, child: BoutonSigh(key: const Key('sessions:ouvrir'), libelle: 'Ouvrir ma caisse', icone: LucideIcons.lockOpen, onPressed: () => afficherOuvertureCaisse(ctx))),
            ],
            const SizedBox(height: 16),
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Sessions', valeur: nombre(sessions.length), icone: LucideIcons.clock),
              KpiSigh(libelle: 'En attente de validation', valeur: nombre(enAttente), icone: LucideIcons.hourglass, ton: enAttente == 0 ? TonSigh.succes : TonSigh.attention),
              KpiSigh(libelle: 'Écarts à qualifier', valeur: nombre(ecartsAQualifier_), icone: LucideIcons.scale, ton: ecartsAQualifier_ == 0 ? TonSigh.succes : TonSigh.attention),
            ]),
            const SizedBox(height: 16),
            TableauSigh(
              titre: 'Sessions de caisse',
              lignes: sessions,
              taillePage: 15,
              triInitial: 'ouvreLe',
              sensInitial: 'desc',
              nomExport: 'sessions-de-caisse',
              messageVide: 'Aucune session.',
              selectionnable: false,
              actionsLigne: (context, s) => [
                BoutonIcone(icone: LucideIcons.printer, libelle: 'Brouillard de caisse', onPressed: () => imprimerBrouillard(context, s)),
                // La validation et la qualification de l'écart sont ABSENTES (pas grisées) pour l'agent de la session : il ne valide ni ne qualifie jamais sa propre caisse.
                if (peutValider && s['statut'] == statutSessionEnAttente && '${s['utilisateur']}' != c.magasin.cleActeur)
                  BoutonSigh(key: Key('sessions:valider:${s['id']}'), libelle: 'Valider la clôture', icone: LucideIcons.circleCheck, taille: TailleBouton.sm, onPressed: () => _valider(context, c, s)),
                if (peutQualifier && statutEcart(s, mvts) == ecartEnAttenteQualification && '${s['utilisateur']}' != c.magasin.cleActeur)
                  BoutonSigh(
                      key: Key('sessions:qualifier:${s['id']}'), libelle: 'Qualifier l’écart', icone: LucideIcons.scale, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _qualifier(context, c, s)),
              ],
              colonnes: [
                ColonneTableau(cle: 'numero', libelle: 'Session', sansCoupure: true),
                ColonneTableau(cle: 'utilisateurNom', libelle: 'Caissier', texte: (s) => '${s['utilisateurNom'] ?? s['utilisateur']}'),
                ColonneTableau(cle: 'poste', libelle: 'Poste', texte: (s) => '${s['poste'] ?? '—'}'),
                ColonneTableau(cle: 'ouvreLe', libelle: 'Ouverte le', texte: (s) => '${s['ouvreLe'] ?? ''}'),
                ColonneTableau(cle: 'tiroir', libelle: 'Tiroir', texte: (s) => '${s['tiroir'] ?? '—'}'),
                ColonneTableau(cle: 'montantOuverture', libelle: 'Fond reporté', droite: true, texte: (s) => m(s['montantOuverture'])),
                ColonneTableau(cle: 'montantTheorique', libelle: 'Théorique', droite: true, texte: (s) => s['montantTheorique'] == null ? '—' : m(s['montantTheorique'])),
                ColonneTableau(cle: 'montantReel', libelle: 'Compté', droite: true, texte: (s) => s['montantReel'] == null ? '—' : m(s['montantReel'])),
                ColonneTableau(cle: 'ecart', libelle: 'Écart', droite: true, texte: (s) => s['ecart'] == null ? '—' : m(s['ecart'])),
                ColonneTableau(cle: 'statut', libelle: 'Statut'),
                ColonneTableau(
                    cle: 'ecartStatut',
                    libelle: 'Écart',
                    texte: (s) {
                      final st = statutEcart(s, mvts);
                      return st == null ? 'Sans écart' : (st == ecartEnAttenteQualification ? 'À qualifier (compte d’attente)' : 'Qualifié : ${regularisationDeEcart(s, mvts)?['qualification'] == qualificationManquant ? 'manquant' : 'excédent'}');
                    }),
              ],
            ),
          ]);
        });
  }

  /// QUALIFIER L'ÉCART (comptable) : manquant (charge) ou excédent (produit), écriture de régularisation datée et motivée ; la session close n'est pas réécrite.
  void _qualifier(BuildContext ctx, ContexteEcran c, Fiche s) {
    final ecart = n(s['ecart']);
    final form = ControleurFormulaire([
      ChampDef(
          nom: 'qualification',
          libelle: 'Qualification',
          type: TypeChamp.select,
          requis: true,
          options: const [OptionChamp(qualificationManquant, 'Manquant (charge)'), OptionChamp(qualificationExcedent, 'Excédent (produit)')]),
      const ChampDef(nom: 'motif', libelle: 'Motif de la régularisation', type: TypeChamp.textarea, requis: true, lignes: 2, col: ColChamp.plein),
    ], {'qualification': ecart < 0 ? qualificationManquant : qualificationExcedent});
    afficherModale<void>(ctx,
        titre: 'Qualifier l’écart de caisse',
        sousTitre: 'Session ${s['numero']} — écart ${money(ecart)} (motif du caissier : ${s['motifEcart'] ?? '—'})',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('ecart:qualifier:valider'),
                  libelle: 'Qualifier et valider',
                  icone: LucideIcons.scale,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final r = SessionCaissePoste.qualifierEcart(c.magasin, s, role: c.role, qualification: '${v['qualification']}', motif: '${v['motif']}', maintenant: c.magasin.horloge());
                    if (!r.ok) {
                      ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Écart de la session ${s['numero']} régularisé.', type: TypeToast.succes, detail: 'Écriture de régularisation équilibrée posée en brouillon ; la session n’est pas réécrite.');
                  }),
            ]);
  }

  void _valider(BuildContext ctx, ContexteEcran c, Fiche s) {
    final r = SessionCaissePoste.validerCloture(c.magasin, s, role: c.role, maintenant: c.magasin.horloge());
    if (!r.ok) {
      ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
      return;
    }
    ToastsSigh.afficher(ctx, 'Session ${s['numero']} clôturée (validée).', type: TypeToast.succes);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'ÉCRAN « REMBOURSEMENTS À EFFECTUER » (m8-remboursements-caisse)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// `m8-remboursements-caisse` — « Bons de retour et remboursements » (Direction de Baguidi, 23/11/2026) : proposer un bon sur un AVOIR (donc sur le reçu d'origine), le faire VALIDER (pharmacien ou
/// comptable), puis le REMBOURSER en espèces dans la session ouverte ; l'alimentation de caisse depuis le coffre ; le crédit des patients. Sans bon validé, aucun remboursement ; un avoir ne se rembourse
/// jamais deux fois.
class EcranRemboursementsCaisse extends StatelessWidget with EcranMaquette {
  const EcranRemboursementsCaisse({super.key});

  @override
  String get titre => 'Bons de retour et remboursements';

  @override
  String get description => 'Proposer, valider et payer les remboursements (retour de médicament, erreur de facturation, prise en charge tardive) ; alimenter la caisse depuis le coffre.';

  @override
  String get regle =>
      'Un remboursement exige un bon de retour ou d’avoir validé (un seul geste, « valider un remboursement » : le pharmacien pour un retour de médicament, la DAF ou le comptable pour les autres motifs), rattaché à un avoir ou à un trop-perçu conservé, donc au reçu d’origine : un même reçu ne se rembourse jamais deux fois. Le remboursement est un décaissement d’espèces de la session ouverte ; l’écriture est équilibrée : débit des clients (411) pour une facture payée remboursée sur avoir, débit du crédit patient (4191) pour la restitution d’un crédit, crédit de la caisse. Le crédit d’un patient reste attaché à son dossier, jamais au caissier. L’alimentation depuis le coffre est un mouvement interne ; le compte du coffre se règle aux paramètres de clinique.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mg = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([mg.collection(colBonsRetour), mg.collection(colMouvementsCaisse), mg.collection(colSessionsCaisse), mg.collection(colVersements), mg.collection('avoirs')]),
        builder: (ctx, _) {
          final g = gestesEcran(c);
          final peutTenir = g.peut(c.role, gesteCaisseSession);
          final peutApprovisionner = g.peut(c.role, gesteApprovisionnerCaisse);
          final peutValider = g.peut(c.role, gesteCaisseValiderBonRetour);
          final peutFinancier = g.peut(c.role, gesteCaisseValiderCloture);
          final ouverte = SessionCaissePoste.ouverte(mg);
          final bons = [...mg.collection(colBonsRetour).actives]..sort((a, b) => '${b['propositionLe']}'.compareTo('${a['propositionLe']}'));
          final file = remboursementsAEffectuer(bons, mg.collection(colMouvementsCaisse).toutes);
          final liq = SessionCaissePoste.liquidite(mg, c.aujourdhui);
          final aValider = bons.where((b) => b['statut'] == statutBonPropose).toList();
          final avoirs = mg.collection('avoirs').actives.where((a) => a['remboursement'] != 'especes').toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (liq.alerte != null) ...[
              NoteSigh('${liq.alerte!.code} : ${liq.alerte!.motif}', key: const Key('remboursements:liquidite'), ton: TonSigh.attention, icone: LucideIcons.triangleAlert),
              const SizedBox(height: 12),
            ],
            if (ouverte == null)
              const NoteSigh('Aucune session ouverte : les remboursements se paient dans une session ouverte à votre nom.', key: Key('remboursements:sans-session'), icone: LucideIcons.lock),
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Remboursements à effectuer', valeur: nombre(file.length), icone: LucideIcons.handCoins, ton: file.isEmpty ? TonSigh.succes : TonSigh.attention, indice: money(file.fold<num>(0, (a, e) => a + e.reste))),
              KpiSigh(libelle: 'Bons à valider', valeur: nombre(aValider.length), icone: LucideIcons.hourglass, ton: aValider.isEmpty ? TonSigh.succes : TonSigh.attention),
              KpiSigh(libelle: 'Espèces de la session', valeur: ouverte == null ? '—' : money(liq.especes), icone: LucideIcons.banknote),
            ]),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (c.droit.editer)
                BoutonSigh(key: const Key('remboursements:proposer'), libelle: 'Proposer un bon de retour', icone: LucideIcons.filePlus, onPressed: () => _proposer(ctx, c, avoirs)),
              if (peutApprovisionner && mg.collection(colSessionsCaisse).actives.any((s) => s['statut'] == statutSessionOuverte))
                BoutonSigh(key: const Key('remboursements:alimenter'), libelle: 'Approvisionner la caisse depuis le coffre', icone: LucideIcons.landmark, variante: VarianteBouton.secondaire, onPressed: () => _alimenter(ctx, c)),
            ]),
            const SizedBox(height: 16),
            TableauSigh(
              titre: 'Bons de retour et d’avoir',
              lignes: bons,
              taillePage: 15,
              triInitial: 'propositionLe',
              sensInitial: 'desc',
              nomExport: 'bons-de-retour',
              messageVide: 'Aucun bon de retour.',
              selectionnable: false,
              actionsLigne: (context, b) => [
                // Un motif autre que le retour de médicament relève de la validation financière : la commande est absente pour qui ne la détient pas.
                if (peutValider && b['statut'] == statutBonPropose && (b['motifCode'] == motifRetourMedicament || peutFinancier)) ...[
                  BoutonSigh(key: Key('bons:valider:${b['id']}'), libelle: 'Valider', icone: LucideIcons.circleCheck, taille: TailleBouton.sm, onPressed: () => _decider(context, c, b, refuser: false)),
                  BoutonSigh(key: Key('bons:refuser:${b['id']}'), libelle: 'Refuser', variante: VarianteBouton.secondaire, taille: TailleBouton.sm, onPressed: () => _decider(context, c, b, refuser: true)),
                ],
                if (peutTenir && ouverte != null && b['statut'] == statutBonValide && file.any((e) => e.bon['id'] == b['id']))
                  BoutonSigh(key: Key('bons:rembourser:${b['id']}'), libelle: 'Rembourser', icone: LucideIcons.banknote, taille: TailleBouton.sm, onPressed: () => _rembourser(context, c, b)),
              ],
              colonnes: [
                ColonneTableau(cle: 'numero', libelle: 'Bon', sansCoupure: true),
                ColonneTableau(cle: 'avoirReference', libelle: 'Avoir ou trop-perçu', sansCoupure: true, texte: (b) => '${b['avoirReference'] ?? b['tropPercuNumero'] ?? '—'}'),
                ColonneTableau(cle: 'factureNumero', libelle: 'Reçu d’origine', sansCoupure: true),
                ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (b) => '${b['patient'] ?? '—'}'),
                ColonneTableau(cle: 'motif', libelle: 'Motif'),
                ColonneTableau(cle: 'montant', libelle: 'Montant', droite: true, texte: (b) => m(b['montant'])),
                ColonneTableau(cle: 'statut', libelle: 'Statut'),
              ],
            ),
          ]);
        });
  }

  void _proposer(BuildContext ctx, ContexteEcran c, List<Fiche> avoirs) {
    final form = ControleurFormulaire([
      ChampDef(
          nom: 'avoir',
          libelle: 'Avoir (reçu d’origine)',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          options: [for (final a in avoirs) OptionChamp('${a['id']}', '${a['reference']} — ${a['factureNumero']} — ${a['patient']} — ${money(a['montant'])}')]),
      ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.select, requis: true, options: [for (final e in motifsRemboursement.entries) OptionChamp(e.key, e.value)]),
      const ChampDef(nom: 'montant', libelle: 'Montant (FCFA)', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ], {});
    afficherModale<void>(ctx,
        titre: 'Proposer un bon de retour',
        sousTitre: 'Le bon se rattache à un avoir, donc au reçu d’origine',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('bons:proposer:valider'),
                  libelle: 'Proposer',
                  icone: LucideIcons.send,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    final r = SessionCaissePoste.proposerBon(c.magasin, '${v['avoir']}',
                        montant: n(num.tryParse('${v['montant']}'.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'))), motifCode: '${v['motif']}', maintenant: c.magasin.horloge(), observations: '${v['observations'] ?? ''}');
                    if (!r.ok) {
                      ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Bon ${r.fiche!['numero']} proposé : en attente de validation.', type: TypeToast.succes);
                  }),
            ]);
  }

  void _decider(BuildContext ctx, ContexteEcran c, Fiche b, {required bool refuser}) {
    if (!refuser) {
      final r = SessionCaissePoste.validerBon(c.magasin, b, role: c.role, maintenant: c.magasin.horloge());
      if (!r.ok) {
        ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
        return;
      }
      ToastsSigh.afficher(ctx, 'Bon ${b['numero']} validé.', type: TypeToast.succes);
      return;
    }
    final form = ControleurFormulaire(const [ChampDef(nom: 'motif', libelle: 'Motif du refus', type: TypeChamp.textarea, requis: true, lignes: 2, col: ColChamp.plein)], {});
    afficherModale<void>(ctx,
        titre: 'Refuser le bon',
        sousTitre: '${b['numero']}',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Refuser le bon',
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final r = SessionCaissePoste.validerBon(c.magasin, b, role: c.role, maintenant: c.magasin.horloge(), refuser: true, motifRefus: '${v['motif']}');
                    if (!r.ok) {
                      ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste);
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Bon ${b['numero']} refusé.', type: TypeToast.info);
                  }),
            ]);
  }

  void _rembourser(BuildContext ctx, ContexteEcran c, Fiche b) {
    final r = SessionCaissePoste.rembourser(c.magasin, b, role: c.role, maintenant: c.magasin.horloge());
    if (!r.ok) {
      ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
      return;
    }
    ToastsSigh.afficher(ctx, 'Remboursement ${r.mouvement!['numero']} payé : ${money(r.mouvement!['montant'])}.', type: TypeToast.succes, detail: 'Écriture équilibrée posée en brouillon.');
  }

  void _alimenter(BuildContext ctx, ContexteEcran c) {
    final ouvertes = [for (final s in c.magasin.collection(colSessionsCaisse).actives) if (s['statut'] == statutSessionOuverte) s];
    final form = ControleurFormulaire([
      ChampDef(
          nom: 'session',
          libelle: 'Session à approvisionner',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          options: [for (final s in ouvertes) OptionChamp('${s['id']}', '${s['numero']} — ${s['utilisateurNom'] ?? s['utilisateur']} — poste ${s['poste'] ?? '—'}${'${s['tiroir'] ?? ''}'.isEmpty ? '' : ' — tiroir ${s['tiroir']}'}')]),
      const ChampDef(nom: 'montant', libelle: 'Montant (FCFA)', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'motif', libelle: 'Motif (facultatif)', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ], {'session': ouvertes.isEmpty ? '' : '${ouvertes.first['id']}'});
    afficherModale<void>(ctx,
        titre: 'Approvisionner la caisse depuis le coffre',
        sousTitre: 'Mouvement interne tracé et signé : aucune recette',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('alimentation:valider'),
                  libelle: 'Alimenter',
                  icone: LucideIcons.landmark,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final r = SessionCaissePoste.alimenter(c.magasin,
                        session: c.magasin.collection(colSessionsCaisse).parId('${v['session']}'),
                        role: c.role, montant: n(num.tryParse('${v['montant']}'.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'))), maintenant: c.magasin.horloge(), motif: '${v['motif'] ?? ''}');
                    if (!r.ok) {
                      ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Caisse approvisionnée de ${money(r.mouvement!['montant'])}.', type: TypeToast.succes, detail: 'Mouvement signé par ${acteur(c).nom} ; écriture équilibrée posée en brouillon.');
                  }),
            ]);
  }
}
