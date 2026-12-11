import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../donnees/magasin.dart' show EcritureRefusee;
import '../../donnees/parametres_aib.dart' show comptesAib;
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'pai_commun.dart';

/// `m11-validation` — « Validation de la paie » : aucun bulletin ne se diffuse sans la validation FORMELLE de la Direction. Un lot = une période ; valider
/// le lot passe tous ses bulletins « à valider » en « validé » (annulable, journalisé). Signer n'est pas saisir : la commande « Valider le lot » est
/// derrière le droit d'écrire DE L'ÉCRAN (la Direction l'a par surcharge d'écran, le module M11 lui restant en lecture) — ABSENTE sans lui, jamais grisée.
///
/// A2 : « signer n'est pas saisir ». Le comptable (qui génère) n'a que la lecture de cet écran ; le validateur est l'agent CONNECTÉ (E687 corrigé : plus
/// de nom écrit en dur) et il ne peut pas être celui qui a généré le lot (refus nommé). B6 : valider un lot pose l'ÉCRITURE DE PAIE en brouillon (RG-10
/// contrôlé avant écriture, refus nommé sinon), et un lot validé se DIFFUSE (statut « Diffusé »), commande absente sans le droit d'écrire.
///
/// Écarts portés : (E685) la maquette offrait le bouton à tout profil qui ouvre l'écran (corrigé à la maquette, porté derrière `droit.editer`).
///
/// PAIE V2 (Direction, 06/12/2026) : la validation est un VERROUILLAGE DÉFINITIF (plus d'« Annuler » : les bulletins portent `verrouille`, ne se recalculent plus) ; l'écriture
/// passe le contrôle commun du domaine comptable (`cpaRefusEquilibreAuto`, RG-10) et ses charges sont VENTILÉES par service vers les centres analytiques (`paiVentilerPiece`).
class EcranValidationPaie extends StatelessWidget with EcranMaquette {
  const EcranValidationPaie({super.key});

  @override
  String get titre => 'Validation de la paie';

  @override
  String get description => 'Soumission des bulletins à la Direction pour validation avant diffusion aux agents.';

  @override
  String get regle => 'Aucun bulletin ne peut être diffusé sans validation formelle de la Direction.';

  static Map<String, Object?> _ligne(PaiLot l) => {'id': l.periode, 'periode': l.periode, 'nb': l.nb, 'brut': l.brut, 'cnss': l.cnss, 'net': l.net, 'aValider': l.aValider, 'valides': l.valides, '_l': l};
  static PaiLot _lot(Map<String, Object?> l) => l['_l'] as PaiLot;

  Future<void> _valider(BuildContext ctx, ContexteEcran c, PaiLot l) async {
    final col = c.magasin.collection('bulletins');
    final lot = col.actives.where((b) => b['periode'] == l.periode && b['statutBulletin'] == 'a_valider').toList();
    // Un agent à valeur d'attente n'entre pas dans une paie validée SANS signalement nommé : la confirmation les nomme, le journal les retient.
    final attente = paiSignalementValeursAttente(lot);
    // CONTRÔLES AVANT SIGNATURE : la pièce est construite d'abord, son écart est DIT (il doit être nul).
    final controle = paiPieceDePaie(l.periode, lot, date: iso(c.aujourdhui), ecritures: c.magasin.collection('ecritures').toutes, montantTexte: money, compteAibRetenu: comptesAib(c.magasin, c.aujourdhui).retenu);
    final ok = await confirmerSigh(ctx,
        titre: 'Valider la paie de ${l.periode} ?',
        message:
            'Cette validation autorise la diffusion de ${l.nb} bulletin(s) pour un net à payer total de ${money(l.net)}. Elle est DÉFINITIVE : les bulletins sont verrouillés et ne se recalculent plus. L’opération est journalisée au nom de l’agent connecté, et l’écriture de paie est posée en brouillon.\n\nContrôle de l’écriture : débit ${money(controle.debit)}, crédit ${money(controle.credit)}, écart ${money((controle.debit - controle.credit).abs())}.${attente == null ? '' : '\n\nATTENTION — $attente'}',
        libelleOk: 'Valider la paie');
    if (!ok || !ctx.mounted) return;
    if (attente != null) {
      c.magasin.journaliser('Paie validée sur valeurs d’attente', 'M11', 'BulletinPaie', l.periode, null, {'signalement': attente, 'agents': paiValeursAttenteDuLot(lot).length});
    }
    // A2 : le validateur est l'agent connecté, jamais celui qui a généré.
    final validateur = acteur(c).nom.isEmpty ? 'Utilisateur non identifié' : acteur(c).nom;
    final refus = paiControleSeparation(lot, validateur, validateurId: acteur(c).utilisateurId);
    if (refus != null) {
      c.magasin.journaliser('Validation de paie refusée', 'M11', 'BulletinPaie', l.periode, null, {'motif': refus});
      ToastsSigh.afficher(ctx, 'Validation refusée.', type: TypeToast.erreur, detail: refus);
      return;
    }
    // E1175 : un net négatif ne se valide pas.
    final netNegatif = paiControleNetNegatif(lot);
    if (netNegatif != null) {
      c.magasin.journaliser('Validation de paie refusée, net négatif', 'M11', 'BulletinPaie', l.periode, null, {'motif': netNegatif});
      ToastsSigh.afficher(ctx, 'Validation refusée.', type: TypeToast.erreur, detail: netNegatif);
      return;
    }
    // B6 : la pièce comptable d'abord (RG-10 contrôlé) ; refusée, rien n'est validé.
    final ecritures = c.magasin.collection('ecritures');
    final piece = paiPieceDePaie(l.periode, lot, date: iso(c.aujourdhui), ecritures: ecritures.toutes, montantTexte: money, compteAibRetenu: comptesAib(c.magasin, c.aujourdhui).retenu);
    if (!piece.ok) {
      c.magasin.journaliser('Écriture de paie refusée, déséquilibre', 'M12', 'Ecriture', paiIdentifiantPiece(l.periode), null, {'debit': piece.debit, 'credit': piece.credit});
      ToastsSigh.afficher(ctx, 'Validation refusée.', type: TypeToast.erreur, detail: piece.refus);
      return;
    }
    // VENTILATION ANALYTIQUE par service (centre dont la fiche rattache le service ; à défaut la Direction), puis le contrôle COMMUN de l'équilibre (RG-10).
    final centres = c.magasin.collection('centresCouts').actives;
    String centreDuService(String service) =>
        '${centres.where((x) => cpaServicesDuCentre(x).contains(normaliser(service))).firstOrNull?['code'] ?? 'direction'}';
    final fiches = paiVentilerPiece(piece.fiches, lot, centreDuService, comptesCharges: {for (final k in const ['remuneration', 'chargesSociales', 'vps']) k: paiComptes[k]!});
    final desequilibre = cpaRefusEquilibreAuto(fiches, origine: 'Écriture de paie');
    if (desequilibre != null) {
      c.magasin.journaliser('Écriture de paie refusée, déséquilibre', 'M12', 'Ecriture', paiIdentifiantPiece(l.periode), null, {'motif': desequilibre.motif});
      ToastsSigh.afficher(ctx, 'Validation refusée.', type: TypeToast.erreur, detail: '${desequilibre.motif} ${desequilibre.geste}');
      return;
    }
    final annulations = <VoidCallback>[];
    try {
      for (final f in fiches) {
        annulations.add(ecritures.inserer({'statut': 'brouillon', ...f}, prefixe: 'ECR').annuler);
      }
    } on EcritureRefusee {
      // le journal refuse (exercice clos) : on défait ce qui a été posé, rien n'est validé
      for (final u in annulations) {
        u();
      }
      ToastsSigh.afficher(ctx, 'Validation refusée.', type: TypeToast.erreur, detail: 'L’écriture de paie de ${l.periode} est refusée par le journal (exercice clos).');
      return;
    }
    for (final b in lot) {
      annulations.add(col.mettreAJour(b['id'], {'statutBulletin': 'valide', 'verrouille': true, 'validePar': validateur, 'valideParId': acteur(c).utilisateurId, 'dateValidation': iso(c.aujourdhui), 'ecritureNumero': piece.numero}));
    }
    // E1174 : les retenues du lot sont écrites (prêts, avances, participations), annulables d'un bloc avec la validation.
    final imputations = paiImputationsDeRetenues(lot,
        prets: c.magasin.collection('pretsEtudes').actives,
        avances: c.magasin.collection('avances').actives,
        participations: c.magasin.collection('participations').actives,
        date: iso(c.aujourdhui),
        acteur: validateur);
    for (final i in imputations) {
      annulations.add(c.magasin.collection(i.collection).mettreAJour(i.id, i.champs));
    }
    c.magasin.journaliser('Paie validée et verrouillée', 'M11', 'BulletinPaie', l.periode, null,
        {'bulletins': lot.length, 'ecriture': piece.numero, 'debit': piece.debit, 'credit': piece.credit, 'validePar': validateur});
    // VERROUILLAGE DÉFINITIF : aucune annulation n'est offerte (une régularisation passe par la paie suivante).
    ToastsSigh.afficher(ctx, 'Paie de ${l.periode} validée par $validateur.',
        type: TypeToast.succes,
        detail: '${lot.length} bulletin(s) verrouillé(s) et autorisé(s) à la diffusion ; écriture ${piece.numero} posée en brouillon (débit = crédit = ${money(piece.debit)}) ; ${imputations.length} retenue(s) imputée(s).');
  }

  Future<void> _diffuser(BuildContext ctx, ContexteEcran c, PaiLot l) async {
    final ok = await confirmerSigh(ctx,
        titre: 'Diffuser la paie de ${l.periode} ?',
        message: 'Les bulletins validés (${l.aDiffuser}) seront remis aux agents. La diffusion est journalisée au nom de l’agent connecté.',
        libelleOk: 'Diffuser');
    if (!ok || !ctx.mounted) return;
    final col = c.magasin.collection('bulletins');
    final annulations = [
      for (final b in col.actives.where((b) => b['periode'] == l.periode && b['statutBulletin'] == 'valide'))
        col.mettreAJour(b['id'], {'statutBulletin': 'diffuse', 'diffusePar': acteur(c).nom.isEmpty ? 'Utilisateur non identifié' : acteur(c).nom, 'dateDiffusion': iso(c.aujourdhui)})
    ];
    ToastsSigh.afficher(ctx, 'Paie de ${l.periode} diffusée.', type: TypeToast.succes, detail: '${annulations.length} bulletin(s) remis aux agents.', annuler: () {
      for (final u in annulations) {
        u();
      }
    });
  }

  void _journal(BuildContext ctx, ContexteEcran c, PaiLot l) {
    final b = trierPar(c.magasin.collection('bulletins').actives.where((x) => x['periode'] == l.periode).toList(), (x) => x['employe']);
    num f(Map<String, Object?> r, String k) => nombreOuZero(r[k]);
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: 'Journal de paie — validation',
            sousTitre: l.periode,
            cartouche: [
              ('Période', l.periode),
              ('Bulletins', nombre(l.nb)),
              ('Masse salariale brute', money(l.brut)),
              ('Net à payer', money(l.net)),
              ('CNSS totale', money(l.cnss)),
              ('Date d’édition', dateFR(c.aujourdhui)),
            ],
            tableaux: [
              TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Mat.', valeur: (r) => r['matricule']),
                ColonneEtat(libelle: 'Agent', valeur: (r) => r['employe']),
                ColonneEtat(libelle: 'Service', valeur: (r) => r['service']),
                ColonneEtat(libelle: 'Brut', droite: true, valeur: (r) => money(f(r, 'brut'), avecDevise: false), somme: (r) => f(r, 'brut')),
                ColonneEtat(libelle: 'Retenues', droite: true, valeur: (r) => money(f(r, 'totalRetenues'), avecDevise: false), somme: (r) => f(r, 'totalRetenues')),
                ColonneEtat(libelle: 'Net à payer', droite: true, valeur: (r) => money(f(r, 'net'), avecDevise: false), somme: (r) => f(r, 'net')),
                ColonneEtat(libelle: 'Émargement', valeur: (r) => ''),
              ], lignes: b),
              TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Service', valeur: (r) => r['service']),
                ColonneEtat(libelle: 'Rémunérations', droite: true, valeur: (r) => money(f(r, 'r'), avecDevise: false), somme: (r) => f(r, 'r')),
                ColonneEtat(libelle: 'CNSS patronale', droite: true, valeur: (r) => money(f(r, 'c'), avecDevise: false), somme: (r) => f(r, 'c')),
                ColonneEtat(libelle: 'VPS', droite: true, valeur: (r) => money(f(r, 'v'), avecDevise: false), somme: (r) => f(r, 'v')),
              ], lignes: [
                for (final v in paiVentilationParService(b)) {'service': v.service, 'r': v.remunerations, 'c': v.cnssPatronale, 'v': v.vps}
              ]),
            ],
            signatures: [
              const Signature('Le Responsable RH'),
              signComptable(c.magasin),
              signDirection(c.magasin, 'Bon à payer'),
            ]));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: c.magasin.collection('bulletins'),
      builder: (context, _) {
        final lots = paiLots(c.magasin.collection('bulletins').actives);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Le validateur lit ce que le calcul a ÉCARTÉ avant de signer (honoraire de régime répétant une prime NS 132).
          ...avisHonorairesExclus([
            for (final b in c.magasin.collection('bulletins').actives)
              if (b['statutBulletin'] == 'a_valider')
                for (final h in (b['honorairesExclus'] as List? ?? const []).whereType<Map>()) h['message']
          ]),
          ...avisChevauchementsPrimes([
            for (final b in c.magasin.collection('bulletins').actives)
              if (b['statutBulletin'] == 'a_valider')
                for (final h in (b['chevauchementsPrimes'] as List? ?? const []).whereType<Map>()) h['message']
          ]),
          // Les vacations non payées faute de validation de la mère : l'instantané écrit à la génération (le bulletin n'est pas réécrit).
          ...avisVacationsEnAttente([
            for (final b in c.magasin.collection('bulletins').actives)
              if (b['statutBulletin'] == 'a_valider') ('${b['employe'] ?? ''}', vacationsEnAttentePhrase((b['vacationsEnAttente'] as List? ?? const []).length))
          ]),
          KpiGrilleSigh(kpis: [
            KpiSigh(libelle: 'Périodes traitées', valeur: nombre(lots.length), icone: LucideIcons.calendar),
            KpiSigh(libelle: 'Bulletins à valider', valeur: nombre(lots.fold<int>(0, (a, l) => a + l.aValider)), icone: LucideIcons.hourglass, ton: TonSigh.attention),
            KpiSigh(libelle: 'Bulletins validés', valeur: nombre(lots.fold<int>(0, (a, l) => a + l.valides)), icone: LucideIcons.badgeCheck, ton: TonSigh.succes),
            KpiSigh(libelle: 'Net à payer cumulé', valeur: money(lots.fold<num>(0, (a, l) => a + l.net)), icone: LucideIcons.wallet, ton: TonSigh.info),
          ]),
          const SizedBox(height: 16),
          if (lots.isEmpty)
            CorpsVideSigh('Aucun bulletin généré.',
                icone: LucideIcons.fileText,
                indice: 'Lancer le calcul de la paie puis générer les bulletins avant de les soumettre à validation.',
                action: BoutonSigh(libelle: 'Calculer la paie', icone: LucideIcons.calculator, onPressed: () => c.aller('m11-calcul')))
          else
            TableauSigh(
              titre: 'Lots de paie par période',
              lignes: [for (final l in lots) _ligne(l)],
              nomExport: 'validation-paie',
              taillePage: 12,
              colonnes: [
                const ColonneTableau(cle: 'periode', libelle: 'Période', sansCoupure: true),
                const ColonneTableau(cle: 'nb', libelle: 'Bulletins', droite: true),
                ColonneTableau(cle: 'brut', libelle: 'Masse brute', droite: true, texte: (l) => m(l['brut']), rendu: (_, l) => cellMontant(n(l['brut']))),
                ColonneTableau(cle: 'cnss', libelle: 'CNSS totale', droite: true, texte: (l) => m(l['cnss']), rendu: (_, l) => cellMontant(n(l['cnss']))),
                ColonneTableau(cle: 'net', libelle: 'Net à payer', droite: true, texte: (l) => m(l['net']), rendu: (_, l) => cellTexte(m(l['net']), couleur: JetonsShell.navy900, poids: FontWeight.w700)),
                ColonneTableau(
                    cle: 'aValider',
                    libelle: 'Statut',
                    texte: (l) => n(l['aValider']) != 0 ? '${l['aValider']} à valider' : (_lot(l).aDiffuser > 0 ? 'Validé' : 'Diffusé'),
                    rendu: (_, l) => n(l['aValider']) != 0
                        ? BadgeSigh('${l['aValider']} à valider', ton: TonSigh.attention)
                        : (_lot(l).aDiffuser > 0 ? const BadgeSigh('Validé', ton: TonSigh.succes) : const BadgeSigh('Diffusé', ton: TonSigh.navy))),
              ],
              actionsLigne: (ctx, l) => [
                BoutonIcone(icone: LucideIcons.printer, libelle: 'Journal de paie', onPressed: () => _journal(context, c, _lot(l))),
                if (_lot(l).aValider > 0 && c.droit.editer)
                  BoutonSigh(libelle: 'Valider le lot', icone: LucideIcons.badgeCheck, taille: TailleBouton.sm, variante: VarianteBouton.succes, onPressed: () => _valider(context, c, _lot(l)))
                else if (_lot(l).aDiffuser > 0 && c.droit.editer)
                  BoutonSigh(libelle: 'Diffuser', icone: LucideIcons.send, taille: TailleBouton.sm, variante: VarianteBouton.primaire, onPressed: () => _diffuser(context, c, _lot(l))),
              ],
            ),
        ]);
      },
    );
  }
}
