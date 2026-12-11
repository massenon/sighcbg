import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/facture_compagnie_poste.dart';
import '../../donnees/gestes_magasin.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/pil_commun.dart';
import '../pil/pil_filtres_stats.dart';
import 'commun.dart';
import 'suivi.dart';

/// LE RECOUVREMENT DES CRÉANCES D'ASSURANCE (Direction, 06/12/2026) : les fenêtres du dépôt, du lettrage ligne par ligne et des issues d'un rejet (ouvertes depuis « Facture mère assurance »),
/// et la section « Recouvrement » de l'écran « Créances assureurs » (filtres avancés, encours réel, taux de rejet, délai de paiement, file des créances à re-soumettre, export).
///
/// Aucune règle ici : tout se décide dans `packages/domaine/lib/src/assurances/ass_recouvrement.dart`, et s'écrit par `donnees/facture_compagnie_poste.dart`.

/// Le rôle détient-il le geste du lettrage (« Corriger une facture à un tiers payeur (avoir, lettrage) ») ? Sans lui, les commandes du lettrage et des issues sont ABSENTES.
bool peutLettrer(ContexteEcran c) => gestesDuMagasin(c.magasin).peut(c.role, gesteCorrigerFactureTiers);

TonSigh _tonStatut(String s) => switch (s) {
      'soldee' => TonSigh.succes,
      'litige' => TonSigh.danger,
      'partielle' => TonSigh.attention,
      'deposee' => TonSigh.navy,
      'brouillon' => TonSigh.info,
      _ => TonSigh.neutre,
    };

/// La pastille du statut de recouvrement d'une facture à la compagnie.
Widget badgeRecouvrement(String statut) => BadgeSigh(assLibelleStatutRecouvrement(statut), ton: _tonStatut(statut));

void _refus(BuildContext ctx, String titre, ({String code, String motif, String geste})? r) =>
    ToastsSigh.afficher(ctx, '$titre (${r?.code ?? ''}).', type: TypeToast.erreur, detail: '${r?.motif ?? ''} ${r?.geste ?? ''}', duree: const Duration(seconds: 12));

/// MARQUER la facture ENVOYÉE / DÉPOSÉE auprès de la compagnie : la date du dépôt sert au délai de paiement.
void ouvrirDepotBordereau(BuildContext ctx, ContexteEcran c, Fiche r) {
  final ctl = ControleurFormulaire(const [
    ChampDef(nom: 'dateDepot', libelle: 'Date de transmission à l’assureur (envoi ou dépôt)', type: TypeChamp.date, requis: true),
    ChampDef(nom: 'referenceDepot', libelle: 'Accusé de réception (référence)', aide: 'Facultative : la référence de l’accusé de réception remis par la compagnie.'),
  ], {
    'dateDepot': iso(c.aujourdhui)
  });
  afficherModale<void>(ctx,
      titre: 'Transmission de ${r['numero']} à l’assureur',
      // L'AVENANT (10/12/2026) se transmet comme la facture mensuelle ; son écart peut être à RENDRE à l'assureur (rien à recouvrer).
      sousTitre: assEstAvenant(r)
          ? '${r['compagnie']} : avenant à ${r['avenantDeNumero']}, ${n(r['aRendre']) > 0 ? '${money(r['aRendre'])} à rendre (à déduire)' : '${money(r['montantReclame'])} réclamés'}. Le délai de paiement se compte à partir du dépôt.'
          : '${r['compagnie']} : ${money(r['montantReclame'])} réclamés. Le délai de paiement se compte à partir du dépôt.',
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('recouvrement:depot-enregistrer'),
                libelle: 'Marquer transmise',
                icone: LucideIcons.send,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final res = deposerFactureCompagnie(c.magasin, '${r['id']}', date: '${v['dateDepot']}', reference: '${v['referenceDepot'] ?? ''}', auteur: acteur(c).nom);
                  if (!res.ok) {
                    _refus(ctx, 'Dépôt refusé', res.refus);
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, 'Facture ${r['numero']} marquée transmise.', type: TypeToast.succes, annuler: res.annuler, messageAnnulation: 'Dépôt annulé.');
                }),
          ]);
}

/// Le tableau du lettrage d'une facture : chaque ligne (patient, passage), son net, l'accordé, le rejeté, le motif et l'issue.
Widget tableauLettrage(List<Fiche> lignes) => MiniTableauSigh(vide: 'Aucune ligne sur ce bordereau.', colonnes: [
      ColonneMini('Date des soins', (x) => '${x['date'] ?? ''}'.isEmpty ? '—' : dateDe(x['date'])),
      ColonneMini('Patient', (x) => '${x['patientNom'] ?? ''}${'${x['patientCode'] ?? ''}'.isEmpty ? '' : ' (${x['patientCode']})'}${assMentionAdherent(x).isEmpty ? '' : ' — ${assMentionAdherent(x)}'}'),
      ColonneMini('Police / matricule', (x) => '${x['numeroPolice'] ?? ''}'.isEmpty ? '—' : '${x['numeroPolice']}'),
      ColonneMini('Bon', (x) => '${x['bonPriseEnCharge'] ?? ''}'.isEmpty ? '—' : '${x['bonPriseEnCharge']}'),
      ColonneMini('Code MECeF', (x) => '${x['numeroMecef'] ?? ''}'.isEmpty ? '—' : '${x['numeroMecef']}'),
      ColonneMini('Pièce', (x) => x['genre'] == 'reprise' ? '${x['factureNumero'] ?? ''} (re-soumise, ${x['origineNumero']})' : '${x['factureNumero'] ?? ''}'),
      ColonneMini('Net assurance', (x) => money(x['net']), droite: true),
      ColonneMini('Accordé', (x) => money(x['accorde']), droite: true),
      ColonneMini('Rejeté', (x) => n(x['rejete']) > 0 ? money(x['rejete']) : '—', droite: true),
      ColonneMini('Motif du rejet', (x) => '${x['motifLibelle'] ?? ''}'.isEmpty ? '—' : '${x['motifLibelle']}'),
      ColonneMini('Issue', (x) => n(x['rejete']) > 0 ? assLibelleIssue(x['issue']) : '—'),
    ], lignes: lignes);

String _libelleLigne(Fiche l) => '${l['factureNumero'] ?? l['cle']} — ${l['patientNom'] ?? ''} — ${money(l['net'])}';

/// LE LETTRAGE ligne par ligne : chaque ligne est accordée à 100 % par défaut, le comptable ne saisit que les lignes contestées (montant accordé, motif de rejet obligatoire).
void ouvrirLettrageBordereau(BuildContext ctx, ContexteEcran c, Fiche r) {
  final lignes = assLettrageLignes(r, actives(c, 'factures'));
  final motifs = assMotifsRejet;
  // Les contestations en cours de saisie : clé de la ligne → {accorde, motifCode, note}. Elles partent de celles déjà enregistrées.
  final saisie = ValueNotifier<Map<String, Fiche>>({
    for (final l in lignes)
      if (n(l['rejete']) > 0) '${l['cle']}': {'cle': l['cle'], 'accorde': n(l['accorde']), 'motifCode': l['motifCode'], if (l['note'] != null) 'note': l['note']}
  });
  final libres = [for (final l in lignes) if ('${l['issue']}'.isEmpty) l];
  final ctl = ControleurFormulaire([
    ChampDef(nom: 'ligneContestee', libelle: 'Ligne contestée', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [for (final l in libres) OptionChamp('${l['cle']}', _libelleLigne(l))]),
    const ChampDef(nom: 'montantAccorde', libelle: 'Montant accordé (FCFA)', type: TypeChamp.nombre, aide: 'Ce que la compagnie accepte de payer sur cette ligne ; le reste est rejeté. 0 : ligne rejetée en entier.'),
    ChampDef(nom: 'motifRejet', libelle: 'Motif du rejet', type: TypeChamp.select, requis: true, sansPreselection: true, options: [for (final e in motifs) OptionChamp(e.code, e.libelle)], aide: 'Obligatoire. Liste normalisée, réglée aux Paramètres (validée par la Direction).'),
    const ChampDef(nom: 'noteRejet', libelle: 'Précision (facultative)', col: ColChamp.plein),
  ], {
    'montantAccorde': '0'
  });

  List<Fiche> vue(Map<String, Fiche> s) => [
        for (final l in lignes)
          if (s.containsKey('${l['cle']}') && '${l['issue']}'.isEmpty)
            {
              ...l,
              'accorde': n(s['${l['cle']}']!['accorde']),
              'rejete': n(l['net']) - n(s['${l['cle']}']!['accorde']),
              'motifLibelle': motifs.where((e) => e.code == '${s['${l['cle']}']!['motifCode']}').firstOrNull?.libelle ?? '${s['${l['cle']}']!['motifCode'] ?? ''}',
            }
          else if ('${l['issue']}'.isEmpty)
            {...l, 'accorde': n(l['net']), 'rejete': 0.0, 'motifLibelle': ''}
          else
            l
      ];

  afficherModale<void>(ctx,
      titre: 'Lettrage de ${r['numero']}',
      sousTitre: '${r['compagnie']} : bordereau de ${money(r['montantReclame'])}, ${money(assTotalRegle(r))} encaissés. Chaque ligne est accordée à 100 % : ne saisir que les lignes contestées.',
      taille: TailleModale.xl,
      corps: ValueListenableBuilder<Map<String, Fiche>>(
          valueListenable: saisie,
          builder: (_, s, __) {
            final v = vue(s);
            final accorde = v.fold<double>(0, (a, l) => a + n(l['accorde']));
            final rejete = v.fold<double>(0, (a, l) => a + n(l['rejete']));
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              SingleChildScrollView(scrollDirection: Axis.horizontal, child: tableauLettrage(v)),
              const SizedBox(height: 12),
              NoteSigh(
                  'Total accordé ${money(accorde)} + total rejeté ${money(rejete)} = ${money(accorde + rejete)}, pour un bordereau de ${money(r['montantReclame'])}.',
                  key: const Key('lettrage:totaux'),
                  ton: (accorde + rejete - n(r['montantReclame'])).abs() < 0.001 ? TonSigh.succes : TonSigh.danger,
                  icone: LucideIcons.scale),
              const SizedBox(height: 12),
              if (libres.isNotEmpty) ...[
                FormulaireSigh(controleur: ctl),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  BoutonSigh(
                      key: const Key('lettrage:contester'),
                      libelle: 'Contester cette ligne',
                      icone: LucideIcons.circleSlash,
                      variante: VarianteBouton.secondaire,
                      taille: TailleBouton.sm,
                      onPressed: () {
                        final cle = '${ctl['ligneContestee'] ?? ''}';
                        if (cle.isEmpty) return;
                        saisie.value = {
                          ...saisie.value,
                          cle: {'cle': cle, 'accorde': '${ctl['montantAccorde'] ?? ''}'.trim(), 'motifCode': '${ctl['motifRejet'] ?? ''}', if ('${ctl['noteRejet'] ?? ''}'.trim().isNotEmpty) 'note': '${ctl['noteRejet']}'.trim()}
                        };
                      }),
                  BoutonSigh(
                      key: const Key('lettrage:accorder'),
                      libelle: 'Remettre cette ligne à 100 %',
                      icone: LucideIcons.rotateCcw,
                      variante: VarianteBouton.secondaire,
                      taille: TailleBouton.sm,
                      onPressed: () => saisie.value = {...saisie.value}..remove('${ctl['ligneContestee'] ?? ''}')),
                ]),
              ],
            ]);
          }),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('lettrage:enregistrer'),
                libelle: 'Enregistrer le lettrage',
                icone: LucideIcons.check,
                onPressed: () {
                  final res = lettrerFactureCompagnie(c.magasin, '${r['id']}', role: c.role, maintenant: c.aujourdhui, contestations: saisie.value.values.toList(), auteur: acteur(c).nom);
                  if (!res.ok) {
                    _refus(ctx, 'Lettrage refusé', res.refus);
                    return;
                  }
                  fermer();
                  final f = res.fiche!;
                  ToastsSigh.afficher(ctx, 'Lettrage de ${r['numero']} enregistré.',
                      type: assTotalRejete(f) > 0 ? TypeToast.attention : TypeToast.succes,
                      detail: assTotalRejete(f) > 0
                          ? '${money(assTotalAccorde(f))} accordés, ${money(assTotalRejete(f))} rejetés : décider de l’issue de chaque rejet (recours, report sur le patient, perte sur créance).'
                          : 'Toutes les lignes sont accordées à 100 %.',
                      annuler: res.annuler,
                      messageAnnulation: 'Lettrage annulé.');
                }),
          ]);
}

/// LES TROIS ISSUES d'un montant rejeté : le recours (la ligne entre dans la file « Créances à re-soumettre »), le report sur le patient (facture complémentaire à son nom), la perte sur créance.
void ouvrirIssuesBordereau(BuildContext ctx, ContexteEcran c, Fiche r) {
  final attente = [for (final x in assRejetsDe(r)) if ('${x['issue'] ?? ''}'.isEmpty) x];
  final ctl = ControleurFormulaire([
    ChampDef(
        nom: 'ligneRejetee',
        libelle: 'Ligne rejetée',
        type: TypeChamp.select,
        requis: true,
        col: ColChamp.plein,
        options: [for (final x in attente) OptionChamp('${x['cle']}', '${x['factureNumero'] ?? x['cle']} — ${x['patientNom'] ?? ''} — ${money(x['rejete'])} rejetés (${x['motifLibelle']})')]),
    const ChampDef(nom: 'issueRejet', libelle: 'Issue', type: TypeChamp.select, requis: true, sansPreselection: true, col: ColChamp.plein, options: [
      OptionChamp(assIssueRecours, 'A — Recours : re-soumettre à la compagnie dans le prochain bordereau'),
      OptionChamp(assIssuePatient, 'B — Report sur le patient : facture complémentaire de régularisation à son nom'),
      OptionChamp(assIssuePerte, 'C — Perte sur créance irrécouvrable : solde définitif'),
    ]),
    const ChampDef(
        nom: 'pieceJointeRecours',
        libelle: 'Référence de la pièce justificative du recours',
        col: ColChamp.plein,
        aide: 'Pour un recours : la référence de la pièce (bon de prise en charge retrouvé, copie de la carte, courrier…). Son FICHIER (PDF, JPG ou PNG) se dépose ci-dessous par « Joindre le fichier ».'),
  ]);
  // LA PIÈCE DU RECOURS EST UN FICHIER (Direction, 06/12/2026) : la fiche du document numérisé créée pour ce recours ; son fichier se dépose par la numérisation du poste et vit dans le
  // dossier des scans de l'installation.
  final piece = ValueNotifier<Object?>(null);
  final documents = c.magasin.collection('documentsComptables');
  afficherModale<void>(ctx,
      titre: 'Rejets de ${r['numero']}',
      sousTitre: '${r['compagnie']} : ${money(assRejetsParIssue(r, ''))} rejetés attendent leur issue. Une issue ne se prend qu’une fois.',
      taille: TailleModale.lg,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        FormulaireSigh(controleur: ctl),
        const SizedBox(height: 12),
        ListenableBuilder(
            listenable: Listenable.merge([piece, documents]),
            builder: (cx, _) => piece.value == null
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: BoutonSigh(
                        key: const Key('issue:joindre-fichier'),
                        libelle: 'Joindre le fichier du recours',
                        icone: LucideIcons.paperclip,
                        variante: VarianteBouton.secondaire,
                        taille: TailleBouton.sm,
                        onPressed: () {
                          final ref = '${ctl['pieceJointeRecours'] ?? ''}'.trim();
                          if (ref.isEmpty) {
                            ToastsSigh.afficher(ctx, 'Saisir d’abord la référence de la pièce.', type: TypeToast.erreur);
                            return;
                          }
                          piece.value = creerPieceNumerisee(c, type: typeDocumentRecours, numero: ref, tiers: '${r['compagnie'] ?? r['compagnieCode']}', observations: 'Recours sur ${r['numero']}')['id'];
                        }))
                : CarteSigh(titre: 'Fichier du recours', child: panneauPiece(c, piece.value))),
        const SizedBox(height: 12),
        const NoteSigh(
            'Le report sur le patient crée une facture complémentaire à son nom (la facture d’origine n’est pas modifiée) : son dossier est signalé « Débiteur » jusqu’au règlement. La perte sur créance pose une écriture comptable ; ce n’est pas une remise.',
            icone: LucideIcons.info),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('issue:appliquer'),
                libelle: 'Appliquer l’issue',
                icone: LucideIcons.check,
                onPressed: () async {
                  final cle = '${ctl['ligneRejetee'] ?? ''}';
                  final issue = '${ctl['issueRejet'] ?? ''}';
                  if (cle.isEmpty || issue.isEmpty) {
                    ToastsSigh.afficher(ctx, 'Choisir la ligne rejetée et son issue.', type: TypeToast.erreur);
                    return;
                  }
                  final rejet = attente.firstWhere((x) => '${x['cle']}' == cle);
                  final ok = await confirmerSigh(ctx,
                      titre: 'Confirmer l’issue ?',
                      message: '${assLibelleIssue(issue)} — ${money(rejet['rejete'])} (${rejet['motifLibelle']}), ${rejet['factureNumero'] ?? cle}, ${rejet['patientNom'] ?? ''}.\n\nUne issue ne se défait pas depuis cet écran.',
                      libelleOk: 'Confirmer',
                      dangereux: issue == assIssuePerte);
                  if (!ok || !ctx.mounted) return;
                  // Le recours part avec son FICHIER : la pièce doit être enregistrée et son fichier déposé (refus nommés du domaine sinon).
                  final fichePiece = piece.value == null ? null : documents.parId(piece.value);
                  final res = prendreIssueRejet(c.magasin, '${r['id']}', cle, issue,
                      role: c.role,
                      maintenant: c.aujourdhui,
                      pieceJointe: issue != assIssueRecours ? '' : (fichePiece == null ? '' : intitulePiece(fichePiece)),
                      pieceJointeId: issue == assIssueRecours ? piece.value : null,
                      pieceNumerisee: issue == assIssueRecours && fichePiece != null ? pieceNumerisee(c, piece.value) : null,
                      auteur: acteur(c).nom);
                  if (!res.ok) {
                    _refus(ctx, 'Issue refusée', res.refus);
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, 'Issue enregistrée : ${assLibelleIssue(issue)}.',
                      type: TypeToast.succes,
                      detail: switch (issue) {
                        assIssuePatient => 'Facture complémentaire ${res.facture?['numero']} au nom de ${rejet['patientNom']} : ${money(rejet['rejete'])} à régler à la caisse.',
                        assIssuePerte => 'Perte sur créance de ${money(rejet['rejete'])} : écriture posée en brouillon au journal.',
                        _ => 'La ligne est dans la file « Créances à re-soumettre » : elle entrera dans le prochain brouillon de ${r['compagnie']}.',
                      },
                      annuler: res.annuler,
                      messageAnnulation: 'Issue annulée.');
                }),
          ]);
}

/// La carte du recouvrement d'une facture, pour son tiroir de détail : statut, dépôt, accordé, rejeté, reste, puis le lettrage ligne par ligne.
Widget carteRecouvrement(ContexteEcran c, Fiche r) {
  final toutes = actives(c, 'facturesMere');
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    DescListeSigh([
      ('Statut de recouvrement', assLibelleStatutRecouvrement(assStatutRecouvrement(r, meres: toutes))),
      ('Déposée le', '${r['deposeeLe'] ?? ''}'.isEmpty ? 'Non déposée' : '${dateDe(r['deposeeLe'])}${'${r['depotReference'] ?? ''}'.isEmpty ? '' : ' (${r['depotReference']})'}'),
      ('Lettrage', assEstLettree(r) ? 'Lettrée le ${dateDe((r['lettrage'] as Map)['le'])} par ${(r['lettrage'] as Map)['par']}' : 'Non lettrée : chaque ligne est tenue pour accordée à 100 %'),
      ('Total accordé', money(assTotalAccorde(r))),
      ('Total rejeté', money(assTotalRejete(r))),
      ('Reste à recevoir de la compagnie', money(assResteARecouvrer(r))),
      if (assTotalRejete(r) > 0) ('Rejets sans issue (en litige)', money(assRejetsParIssue(r, ''))),
    ]),
    const SizedBox(height: 16),
    CarteSigh(
        titre: 'Bordereau par patient et par passage — lettrage',
        child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: tableauLettrage(assNommerAdherents(assLettrageLignes(r, actives(c, 'factures')), factures: actives(c, 'factures'), couvertures: actives(c, 'couverturesAssurance'))))),
  ]);
}

String _taux(double? t) => t == null ? 'Non calculable' : pourcent(t);

/// LA SECTION « RECOUVREMENT » de l'écran « Créances assureurs » : filtres avancés (période, compagnie, statut, motif), encours réel, taux de rejet par compagnie, par caissier et par service,
/// délai moyen de paiement, file des créances à re-soumettre. Chaque tableau s'exporte par le kit (droit d'exporter, CSV ou Excel, journal).
class SectionRecouvrement extends StatefulWidget {
  const SectionRecouvrement({super.key});

  @override
  State<SectionRecouvrement> createState() => _EtatSectionRecouvrement();
}

class _EtatSectionRecouvrement extends State<SectionRecouvrement> {
  ControleurFormulaire? _f;
  /// Les champs du bandeau : ceux du contrôleur, sans la tranche d’âge (elle n’a pas de sens pour une facture à la compagnie).
  List<String> get _noms => [for (final ch in _f!.champs) if (ch.nom != 'age') ch.nom];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_f != null) return;
    final c = ContexteEcran.of(context);
    _f = pilControleurAvance(sexe: false, extras: [
      ChampDef(nom: 'compagnie', libelle: 'Compagnie', type: TypeChamp.select, options: [
        const OptionChamp('', 'Toutes les compagnies'),
        for (final a in actives(c, 'assureurs')) OptionChamp('${a['code']}', '${a['nom']}'),
      ]),
      ChampDef(nom: 'statutRecouvrement', libelle: 'Statut de recouvrement', type: TypeChamp.select, options: [
        const OptionChamp('', 'Tous les statuts'),
        for (final s in assStatutsRecouvrement)
          if (s.$1 != 'brouillon') OptionChamp(s.$1, s.$2),
      ]),
      ChampDef(nom: 'motifRejet', libelle: 'Motif de rejet', type: TypeChamp.select, options: [
        const OptionChamp('', 'Tous les motifs'),
        for (final e in assMotifsRejet) OptionChamp(e.code, e.libelle),
      ]),
    ]);
    pilLierPeriode(_f!, () => ContexteEcran.of(context).aujourdhui);
    _f!.addListener(_surChangement);
  }

  void _surChangement() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _f?.removeListener(_surChangement);
    _f?.dispose();
    super.dispose();
  }

  Widget _tauxRejet(String titre, String axe, String nom, List<AssTauxRejet> lignes) => TableauSigh(
        titre: titre,
        nomExport: nom,
        taillePage: 10,
        messageVide: 'Aucune facture instruite (lettrée ou soldée) sur cette sélection : le taux de rejet n’est pas calculable.',
        lignes: [
          for (final t in lignes) {'id': t.cle, 'axe': t.libelle, 'base': t.base, 'rejete': t.rejete, 'taux': t.taux}
        ],
        colonnes: [
          ColonneTableau(cle: 'axe', libelle: axe),
          ColonneTableau(cle: 'base', libelle: 'Net instruit', droite: true, texte: (r) => money(r['base'])),
          ColonneTableau(cle: 'rejete', libelle: 'Rejeté', droite: true, texte: (r) => money(r['rejete'])),
          ColonneTableau(cle: 'taux', libelle: 'Taux de rejet', droite: true, texte: (r) => _taux(r['taux'] as double?)),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final f = _f!;
    return ListenableBuilder(
        listenable: ecoute(c, ['facturesMere', 'factures', 'assureurs', 'parametres']),
        builder: (context, _) {
          final meres = actives(c, 'facturesMere');
          final rec = assRecouvrement(
              meres: meres,
              factures: actives(c, 'factures'),
              du: pilBorne(f, 'du'),
              au: pilBorne(f, 'au'),
              compagnie: pilBorne(f, 'compagnie'),
              statut: pilBorne(f, 'statutRecouvrement'),
              motif: pilBorne(f, 'motifRejet'));
          final file = assCreancesAResoumettre(meres, compagnieCode: pilBorne(f, 'compagnie'));
          return Column(key: const Key('recouvrement:section'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const TitreSectionRecouvrement(),
            const SizedBox(height: 12),
            pilBandeauAvance(f, _noms),
            const SizedBox(height: 16),
            SyntheseKpisSigh(kpis: [
              KpiSigh(libelle: 'En attente de paiement', valeur: money(rec.encours.attente), indice: 'accordé ou non contesté, pas encore versé', icone: LucideIcons.hourglass, ton: TonSigh.attention),
              KpiSigh(libelle: 'En litige / recours', valeur: money(rec.encours.litige), indice: 'rejets sans issue, recours à re-soumettre', icone: LucideIcons.scale, ton: TonSigh.danger),
              KpiSigh(libelle: 'Irrécouvrable', valeur: money(rec.encours.irrecouvrable), indice: 'pertes sur créance', icone: LucideIcons.circleOff, ton: TonSigh.neutre),
              KpiSigh(libelle: 'Reporté sur les patients', valeur: money(rec.encours.reportePatients), indice: 'factures complémentaires', icone: LucideIcons.userRound, ton: TonSigh.info),
            ]),
            const SizedBox(height: 16),
            TableauSigh(
              titre: 'Factures aux compagnies — recouvrement',
              nomExport: 'recouvrement-factures-compagnies',
              taillePage: 15,
              triInitial: 'dateEmission',
              sensInitial: 'desc',
              messageVide: 'Aucune facture à la compagnie validée ne répond à cette sélection.',
              lignes: rec.bordereaux,
              colonnes: [
                ColonneTableau(cle: 'numero', libelle: 'Numéro', sansCoupure: true, texte: (r) => '${r['numero']}', rendu: (_, r) => monoTexte(r['numero'], poids: FontWeight.w600)),
                const ColonneTableau(cle: 'compagnie', libelle: 'Compagnie'),
                ColonneTableau(cle: 'dateEmission', libelle: 'Émise le', texte: (r) => dateDe(r['dateEmission'])),
                ColonneTableau(cle: 'deposeeLe', libelle: 'Déposée le', texte: (r) => '${r['deposeeLe']}'.isEmpty ? 'Non déposée' : dateDe(r['deposeeLe'])),
                ColonneTableau(cle: 'montantReclame', libelle: 'Bordereau', droite: true, texte: (r) => m(r['montantReclame'])),
                ColonneTableau(cle: 'accorde', libelle: 'Accordé', droite: true, texte: (r) => m(r['accorde'])),
                ColonneTableau(cle: 'regle', libelle: 'Encaissé', droite: true, texte: (r) => m(r['regle'])),
                ColonneTableau(cle: 'rejete', libelle: 'Rejeté', droite: true, texte: (r) => m(r['rejete'])),
                ColonneTableau(cle: 'reste', libelle: 'Reste à recevoir', droite: true, texte: (r) => m(r['reste'])),
                ColonneTableau(cle: 'motifs', libelle: 'Motifs de rejet', texte: (r) => '${r['motifs']}'.isEmpty ? '—' : '${r['motifs']}'),
                ColonneTableau(cle: 'statutLibelle', libelle: 'Statut', texte: (r) => '${r['statutLibelle']}', rendu: (_, r) => badgeRecouvrement('${r['statutRecouvrement']}')),
              ],
            ),
            const SizedBox(height: 16),
            _tauxRejet('Taux de rejet par compagnie', 'Compagnie', 'taux-rejet-par-compagnie', rec.parCompagnie),
            const SizedBox(height: 16),
            _tauxRejet('Taux de rejet par caissier', 'Caissier', 'taux-rejet-par-caissier', rec.parCaissier),
            const SizedBox(height: 16),
            _tauxRejet('Taux de rejet par service', 'Service', 'taux-rejet-par-service', rec.parService),
            const SizedBox(height: 16),
            TableauSigh(
              titre: 'Rejets par motif',
              nomExport: 'rejets-par-motif',
              taillePage: 10,
              messageVide: 'Aucun rejet sur cette sélection.',
              lignes: [
                for (final t in rec.parMotif) {'id': t.cle, 'motif': t.libelle, 'rejete': t.rejete}
              ],
              colonnes: [
                const ColonneTableau(cle: 'motif', libelle: 'Motif de rejet'),
                ColonneTableau(cle: 'rejete', libelle: 'Rejeté', droite: true, texte: (r) => money(r['rejete'])),
              ],
            ),
            const SizedBox(height: 16),
            TableauSigh(
              titre: 'Délai moyen de paiement par compagnie',
              nomExport: 'delai-paiement-par-compagnie',
              taillePage: 10,
              messageVide: 'Aucun règlement daté sur cette sélection : le délai de paiement n’est pas calculable.',
              lignes: [
                for (final d in rec.delais) {'id': d.code, 'compagnie': d.nom, 'nb': d.nbReglements, 'jours': d.joursMoyens}
              ],
              colonnes: [
                const ColonneTableau(cle: 'compagnie', libelle: 'Compagnie'),
                const ColonneTableau(cle: 'nb', libelle: 'Règlements', droite: true),
                ColonneTableau(cle: 'jours', libelle: 'Délai moyen', droite: true, texte: (r) => r['jours'] == null ? 'Non calculable' : '${nombre((r['jours'] as double).round())} j'),
              ],
            ),
            const SizedBox(height: 16),
            TableauSigh(
              key: const Key('recouvrement:file'),
              titre: 'Créances à re-soumettre',
              nomExport: 'creances-a-re-soumettre',
              taillePage: 10,
              messageVide: 'Aucune créance en recours n’attend d’être re-soumise.',
              lignes: [
                for (final e in file) {...e, 'id': '${e['origineMereId']}|${e['origineCle']}'}
              ],
              colonnes: [
                const ColonneTableau(cle: 'compagnie', libelle: 'Compagnie'),
                ColonneTableau(cle: 'origineNumero', libelle: 'Bordereau d’origine', texte: (r) => '${r['origineNumero']}'),
                ColonneTableau(cle: 'factureNumero', libelle: 'Facture patient', texte: (r) => '${r['factureNumero'] ?? r['origineCle']}'),
                ColonneTableau(cle: 'patientNom', libelle: 'Patient', texte: (r) => '${r['patientNom'] ?? ''}'),
                ColonneTableau(cle: 'montant', libelle: 'À re-soumettre', droite: true, texte: (r) => money(r['montant'])),
                ColonneTableau(cle: 'motifLibelle', libelle: 'Motif du rejet', texte: (r) => '${r['motifLibelle']}'),
                ColonneTableau(cle: 'pieceJointe', libelle: 'Pièce jointe au recours', texte: (r) => '${r['pieceJointe'] ?? ''}'),
              ],
              actionsLigne: (ctx, e) => [
                if (e['pieceJointeId'] != null) BoutonIcone(icone: LucideIcons.paperclip, libelle: 'Ouvrir le fichier du recours', onPressed: () => ouvrirPiece(ctx, c, e['pieceJointeId'], lectureSeule: true)),
              ],
            ),
            const SizedBox(height: 12),
            const NoteSigh(
                'Une créance en recours entre dans le prochain brouillon de facture à sa compagnie (« Facture mère assurance » › « Faire le brouillon ») ; elle reste en litige tant que ce bordereau n’est pas validé. Le taux de rejet ne porte que sur les factures instruites (lettrées, ou soldées sans contestation) ; le délai de paiement se compte du dépôt (à défaut, de l’émission) au règlement.',
                icone: LucideIcons.info),
          ]);
        });
  }
}

/// Le titre de la section « Recouvrement » (même gabarit que les titres de carte).
class TitreSectionRecouvrement extends StatelessWidget {
  const TitreSectionRecouvrement({super.key});

  @override
  Widget build(BuildContext context) => const CarteSigh(
      titre: 'Recouvrement des factures aux compagnies',
      child: NoteSigh(
          'Suivi de chaque facture à la compagnie après son dépôt : ce que la compagnie a accordé, ce qu’elle a rejeté et pourquoi, ce qui reste à recevoir. Les montants viennent du lettrage ligne par ligne ; aucune facture patient n’est modifiée.',
          icone: LucideIcons.handCoins));
}
