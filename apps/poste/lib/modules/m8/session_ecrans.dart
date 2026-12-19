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

/// L'identifiant de session proposé d'office : `CAISSE-AAAA-MM-JJ` ; si une session du jour le porte déjà, `CAISSE-AAAA-MM-JJ-2`, `-3`…
String identifiantSessionDuJour(ContexteEcran c) {
  final base = 'CAISSE-${iso(c.aujourdhui)}';
  final pris = {for (final s in c.magasin.collection(colSessionsCaisse).toutes) '${s['tiroir'] ?? ''}'};
  if (!pris.contains(base)) return base;
  var n = 2;
  while (pris.contains('$base-$n')) {
    n++;
  }
  return '$base-$n';
}

/// OUVRIR MA CAISSE : UN SEUL champ « Fond de caisse » (Direction, 01/12/2026 : plus de saisie par coupure, comme à la clôture), comparé au montant attendu (clôture précédente du poste ou fond fixe réglé) ; l'écart est dit dès la validation. Avec le réglage
/// « plusieurs sessions par guichet », le tiroir (identifiant propre à la session) se saisit ici.
void afficherOuvertureCaisse(BuildContext ctx) {
  final c = ContexteEcran.of(ctx);
  final plusieurs = SessionCaissePoste.plusieursParGuichet(c.magasin, c.aujourdhui);
  final attendu = montantAttenduOuverture(c.magasin.collection(colSessionsCaisse).toutes, poste: c.magasin.poste, fondFixe: SessionCaissePoste.fondFixe(c.magasin, c.aujourdhui));
  // Direction, 01/12/2026 : « Session » (ex-« Tiroir ») et « Fond de caisse » sur une rangée ; la session se remplit d'office (CAISSE-AAAA-MM-JJ), modifiable.
  final form = ControleurFormulaire([
    if (plusieurs) const ChampDef(nom: 'tiroir', libelle: 'Session', aide: 'Rempli d’office (CAISSE-date) ; modifiable.'),
    const ChampDef(nom: 'fond', libelle: 'Fond de caisse', type: TypeChamp.nombre, requis: true, aide: 'Le montant des espèces laissées au tiroir.'),
    const ChampDef(nom: 'motif', libelle: 'Motif de l’écart d’ouverture (facultatif)', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
  ], {'fond': '', if (plusieurs) 'tiroir': identifiantSessionDuJour(c)});
  int? fond() => int.tryParse('${form['fond']}'.trim().replaceAll(RegExp(r'\s'), ''));
  final aTraiter = RemboursementsAttendus.de(c);
  afficherModale<void>(ctx,
      titre: 'Ouvrir ma caisse',
      sousTitre: 'Déclarer le fond de caisse reporté (espèces laissées au tiroir)',
      taille: TailleModale.md,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        NoteSigh(
            attendu.montant == null
                ? 'Aucune clôture précédente à ce poste et aucun fond fixe réglé : rien à comparer.'
                : 'Fond de caisse reporté attendu : ${money(attendu.montant)} (${attendu.source == 'fond_fixe' ? 'fond fixe réglé' : 'montant compté à la dernière clôture de ce poste'})${attendu.aConfirmer ? ' — À CONFIRMER : la clôture précédente n’est pas encore validée par la Direction ou le comptable.' : '.'}',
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
              final t = fond() ?? 0;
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
                  final montant = fond();
                  if (montant == null) {
                    ToastsSigh.afficher(ctx, 'Saisir le fond de caisse.', type: TypeToast.erreur, detail: 'Un montant en francs (0 si le tiroir est vide).');
                    return;
                  }
                  final r = SessionCaissePoste.ouvrir(c.magasin,
                      role: c.role, billetage: const {}, maintenant: c.magasin.horloge(), motifEcart: '${form['motif'] ?? ''}', tiroir: plusieurs ? '${form['tiroir'] ?? ''}'.trim() : '', totalDeclare: montant);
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
    if (plusieurs) const ChampDef(nom: 'tiroir', libelle: 'Session', aide: 'Rempli d’office (CAISSE-date) ; modifiable.'),
    const ChampDef(nom: 'motif', libelle: 'Motif de l’ouverture rapide', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein, requis: true, aide: 'Pourquoi l’encaissement ne pouvait pas attendre le comptage du tiroir.'),
  ], {if (plusieurs) 'tiroir': identifiantSessionDuJour(c)});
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

/// CLÔTURER MA CAISSE : « Fond de caisse » (le total compté) ou le BILLETAGE par coupure (les coupures des paramètres de caisse : le total s'en déduit), les totaux
/// DÉCLARÉS des modes hors espèces (TPE, Mobile Money), l'écart PAR MODALITÉ (motif obligatoire s'il n'est pas nul). La session close est verrouillée : elle part en validation.
void afficherClotureCaisse(BuildContext ctx, Fiche session) {
  final c = ContexteEcran.of(ctx);
  final mg = c.magasin;
  final form = ControleurFormulaire([
    const ChampDef(nom: 'fond', libelle: 'Fond de caisse', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers, aide: 'Le total compté ; ou le détailler par coupure ci-dessous.'),
    const ChampDef(nom: 'motif', libelle: 'Motif de l’écart', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
  ], {'fond': ''});
  // LE BILLETAGE (06/12/2026) : les coupures EN SERVICE des paramètres de caisse, jamais une liste écrite ici.
  final coupures = SessionCaissePoste.coupures(mg);
  final billets = ControleurFormulaire([
    for (final cp in coupures) ChampDef(nom: cp.id, libelle: cp.libelle, type: TypeChamp.nombre, col: ColChamp.sixieme),
  ], {for (final cp in coupures) cp.id: ''});
  // LES MODES HORS ESPÈCES : un total déclaré par type que le journal de la session connaît ou qui est en service.
  final horsEspeces = [
    for (final e in ecartsClotureParModalite(
        session: session, versements: mg.collection(colVersements).toutes, mouvements: mg.collection(colMouvementsCaisse).toutes, typesFiches: mg.collection(colTypesVersement).toutes))
      if (!e.especes) e
  ];
  final decl = ControleurFormulaire([
    for (final e in horsEspeces) ChampDef(nom: e.type, libelle: 'Total déclaré — ${e.libelle}', type: TypeChamp.nombre, col: ColChamp.tiers, aide: 'Ticket de télécollecte ou solde marchand. Vide : non déclaré.'),
  ], {for (final e in horsEspeces) e.type: ''});
  int? entier(Object? v) => int.tryParse('${v ?? ''}'.trim().replaceAll(RegExp(r'\s'), ''));
  Map<String, Object?> billetage() => {
        for (final cp in coupures)
          if ('${billets[cp.id] ?? ''}'.trim().isNotEmpty) cp.id: '${billets[cp.id]}'.trim()
      };
  int? compte() {
    final b = billetage();
    if (b.isEmpty) return entier(form['fond']);
    final t = totalBilletage(b, coupures);
    return t.ok ? t.total : null;
  }

  Map<String, num?> declares() => {for (final e in horsEspeces) e.type: entier(decl[e.type])};
  List<EcartModalite> ecarts() => ecartsClotureParModalite(
      session: session,
      versements: mg.collection(colVersements).toutes,
      mouvements: mg.collection(colMouvementsCaisse).toutes,
      typesFiches: mg.collection(colTypesVersement).toutes,
      especesComptees: compte(),
      declares: declares());
  final theorique = ecarts().first.theorique;
  const titre = TextStyle(color: JetonsShell.slate500, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.6);
  afficherModale<void>(ctx,
      titre: 'Clôturer ma caisse',
      sousTitre: 'Session ${session['numero']}',
      taille: TailleModale.lg,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        FormulaireSigh(controleur: form),
        const SizedBox(height: 8),
        ListenableBuilder(
            listenable: Listenable.merge([form, billets]),
            builder: (_, __) {
              final t = compte() ?? 0;
              final ecart = t - theorique;
              return Text('Compté ${money(t)} ; théorique ${money(theorique)} ; écart ${ecart == 0 ? '0' : money(ecart)}.',
                  key: const Key('cloture:total'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ecart == 0 ? JetonsShell.slate800 : JetonsShell.warning600));
            }),
        if (coupures.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('BILLETAGE (FACULTATIF) : NOMBRE DE BILLETS ET DE PIÈCES PAR COUPURE', key: Key('cloture:billetage'), style: titre),
          const SizedBox(height: 6),
          FormulaireSigh(controleur: billets),
        ],
        if (horsEspeces.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('TOTAUX DÉCLARÉS HORS ESPÈCES', key: Key('cloture:declares'), style: titre),
          const SizedBox(height: 6),
          FormulaireSigh(controleur: decl),
          const SizedBox(height: 6),
          ListenableBuilder(
              listenable: Listenable.merge([form, billets, decl]),
              builder: (_, __) => MiniTableauSigh(key: const Key('cloture:ecarts'), colonnes: [
                    ColonneMini('Modalité', (r) => '${r['libelle']}'),
                    ColonneMini('Journal de la session', (r) => m(r['theorique']), droite: true),
                    ColonneMini('Déclaré', (r) => r['declare'] == null ? 'Non déclaré' : m(r['declare']), droite: true),
                    ColonneMini('Écart', (r) => r['ecart'] == null ? '—' : m(r['ecart']), droite: true),
                  ], lignes: [
                    for (final e in ecarts()) e.enFiche()
                  ])),
        ],
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('cloture:valider'),
                libelle: 'Clôturer la session',
                icone: LucideIcons.lock,
                onPressed: () {
                  final b = billetage();
                  final r = SessionCaissePoste.cloturer(mg, session,
                      role: c.role, billetage: b, maintenant: mg.horloge(), motifEcart: '${form['motif'] ?? ''}', totalDeclare: b.isEmpty ? (entier(form['fond']) ?? 0) : null, declares: declares());
                  if (!r.ok) {
                    ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, 'Session ${session['numero']} clôturée : en attente de validation.', type: TypeToast.succes,
                      detail: 'Écart ${money(r.fiche!['ecart'])}${n(r.fiche!['ecart']) == 0 ? '' : ' : il repose au compte d’attente jusqu’à sa qualification par le comptable'}.');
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
          if ((session['billetageCloture'] as List? ?? const []).isNotEmpty)
            BlocTableau(
                TableauEtat(colonnes: [
                  ColonneEtat(libelle: 'Coupure', valeur: (r) => r['libelle']),
                  ColonneEtat(libelle: 'Nombre', valeur: (r) => r['nombre'], droite: true),
                  ColonneEtat(libelle: 'Montant', valeur: (r) => m(r['montant']), droite: true, somme: (r) => n(r['montant'])),
                ], lignes: [
                  for (final l in (session['billetageCloture'] as List)) (l as Map).cast<String, Object?>()
                ]),
                titre: 'Billetage de clôture'),
          if ((session['ecartsModalites'] as List? ?? const []).isNotEmpty)
            BlocTableau(
                TableauEtat(colonnes: [
                  ColonneEtat(libelle: 'Modalité', valeur: (r) => r['libelle']),
                  ColonneEtat(libelle: 'Théorique', valeur: (r) => m(r['theorique']), droite: true),
                  ColonneEtat(libelle: 'Déclaré', valeur: (r) => r['declare'] == null ? 'Non déclaré' : m(r['declare']), droite: true),
                  ColonneEtat(libelle: 'Écart', valeur: (r) => r['ecart'] == null ? '—' : m(r['ecart']), droite: true),
                ], lignes: [
                  for (final l in (session['ecartsModalites'] as List)) (l as Map).cast<String, Object?>()
                ]),
                titre: 'Écart de clôture par modalité'),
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
  String get description => 'Ouvrir et clôturer sa caisse (un seul montant : le fond de caisse), voir le brouillard par mode et par catégorie, valider les clôtures.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection(colSessionsCaisse);
    return FiltreCaissierSessions(
        builder: (caissier, tous) => ListenableBuilder(
        listenable: Listenable.merge([col, c.magasin.collection(colVersements), c.magasin.collection(colMouvementsCaisse), c.magasin.collection(colBonsRetour)]),
        builder: (ctx, _) {
          final g = gestesEcran(c);
          final peutTenir = g.peut(c.role, gesteCaisseSession);
          final peutValider = g.peut(c.role, gesteCaisseValiderCloture);
          final peutQualifier = g.peut(c.role, gesteCaisseQualifierEcart);
          final mvts = c.magasin.collection(colMouvementsCaisse).toutes;
          final ouverte = SessionCaissePoste.ouverte(c.magasin);
          final liq = SessionCaissePoste.liquidite(c.magasin, c.aujourdhui);
          // « Ouvrir les sessions de caisse » depuis « Recettes par caissier » (relecture des manuels, 09/12/2026) : les sessions de CE caissier seulement, jusqu'à « Tous les caissiers ».
          final sessions = [for (final s in col.actives) if (caissier == null || (caiCaissierDeSession(s).isEmpty ? cleAxeNonRenseigne : caiCaissierDeSession(s)) == caissier) s]..sort((a, b) => '${b['ouvreLe']}'.compareTo('${a['ouvreLe']}'));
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
            if (caissier != null) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                NoteSigh('Sessions du caissier : $caissier', key: const Key('sessions:caissier'), icone: LucideIcons.user),
                BoutonSigh(key: const Key('sessions:tous'), libelle: 'Tous les caissiers', variante: VarianteBouton.secondaire, taille: TailleBouton.sm, icone: LucideIcons.users, onPressed: tous),
              ]),
            ],
            const SizedBox(height: 16),
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Sessions', valeur: nombre(sessions.length), icone: LucideIcons.clock),
              KpiSigh(libelle: 'En attente de validation', valeur: nombre(enAttente), icone: LucideIcons.hourglass, ton: enAttente == 0 ? TonSigh.succes : TonSigh.attention),
              KpiSigh(libelle: 'Écarts à qualifier', valeur: nombre(ecartsAQualifier_), icone: LucideIcons.scale, ton: ecartsAQualifier_ == 0 ? TonSigh.succes : TonSigh.attention),
              // Indicateur du 11/12/2026 (`kpiEncaisse` du domaine) : les versements vivants du jour des sessions affichées (filtre du caissier compris) ; « — » sans versement.
              KpiSigh(
                  libelle: 'Encaissé aujourd’hui',
                  valeur: kpiTexteMontant(
                      kpiEncaisse(c.magasin.collection(colVersements).toutes, periode: kpiJour(c.aujourdhui), sessions: {for (final s in sessions) '${s['id']}'})),
                  icone: LucideIcons.banknote,
                  ton: TonSigh.info,
                  indice: caissier == null ? 'sessions affichées, tous modes' : 'sessions de $caissier'),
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
                ColonneTableau(
                    cle: 'ecartsModalites',
                    libelle: 'Écarts hors espèces',
                    triable: false,
                    texte: (s) {
                      final l = [for (final e in (s['ecartsModalites'] as List? ?? const [])) if (e is Map && e['especes'] != true && e['declare'] != null) e];
                      return l.isEmpty ? '—' : [for (final e in l) '${e['libelle']} : ${n(e['ecart']) == 0 ? 'juste' : m(e['ecart'])}'].join(' ; ');
                    }),
                // Une session close est VERROUILLÉE : plus aucun encaissement ne s'y rattache, sa fiche ne se réécrit pas (validation et qualification s'y ajoutent).
                // Libellé lisible par le référentiel des statuts du kit (`statutsMetier`, 10/12/2026), jamais le code brut ; une session close reste verrouillée.
                ColonneTableau(
                    cle: 'statut',
                    libelle: 'Statut',
                    // Texte et non pastille : la colonne est étroite à 1 440 px, une pastille sur quatre lignes se lit mal.
                    texte: (s) => '${statutsMetier['${s['statut']}']?.$1 ?? s['statut']}${s['statut'] == statutSessionOuverte ? '' : ' — verrouillée'}'),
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
        }));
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

/// LE CAISSIER PRÉSÉLECTIONNÉ des « Sessions de caisse » (relecture des manuels, 09/12/2026) : « Ouvrir les sessions de caisse » (Recettes par caissier) dépose le nom du caissier
/// (passerelle des fiches, type `agent`, écran `m8-sessions-caisse`) ; l'écran le prend à l'ouverture, ou déjà ouvert. `null` : tous les caissiers.
class FiltreCaissierSessions extends StatefulWidget {
  const FiltreCaissierSessions({super.key, required this.builder});
  final Widget Function(String? caissier, VoidCallback tous) builder;

  @override
  State<FiltreCaissierSessions> createState() => _EtatFiltreCaissierSessions();
}

class _EtatFiltreCaissierSessions extends State<FiltreCaissierSessions> {
  String? _caissier;
  VoidCallback? _desabonner;

  @override
  void initState() {
    super.initState();
    _caissier = CiblesFiches.prendre(TypeFiche.agent, ecran: 'm8-sessions-caisse');
    _desabonner = CiblesFiches.abonner(TypeFiche.agent, (id) {
      if (mounted) setState(() => _caissier = id);
    }, ecran: 'm8-sessions-caisse');
  }

  @override
  void dispose() {
    _desabonner?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_caissier, () => setState(() => _caissier = null));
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
  String? get regle => null;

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
          final avoirs = mg.collection('avoirs').actives.where((a) => montantCreditDeLAvoir(a) > 0).toList();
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
