import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m10/rhb_circuit.dart' show rhbPlanningPoste;

/// LA CORBEILLE UNIQUE DES DÉCISIONS DE LA DIRECTION (vague 2, Direction, 06/12/2026). Elle LIT les demandes existantes des modules — rien n'est recopié — et,
/// quand le module EXPOSE sa fonction de décision, elle l'APPELLE (jamais une seconde règle) :
///  * congés et ordres de mission (M10) : `PlanningRhPoste.trancher` (circuit, étape, auto-validation, avis du chef : refus nommés du module) ;
///  * notes de service soumises (M13) : `admTransitionNote` (publier ou renvoyer avec motif).
/// Les demandes dont la décision vit encore DANS l'écran du module (bons de besoins, bons de commande) s'affichent avec « Ouvrir » : la décision se prend à
/// son écran, tant que le module n'expose pas sa fonction (hunks décrits dans `docs/modifications/admin-ged-rapports-v2-06-12.md`). Rejeter exige un motif.
class CorbeilleDecisionsDirection extends StatelessWidget {
  const CorbeilleDecisionsDirection({super.key});

  static const _collections = ['conges', 'missions', 'notesService', 'besoins', 'commandes', 'personnel'];

  List<Fiche> _lignes(Magasin m) {
    String agent(Object? id) => '${m.collection('personnel').parId(id)?['nomComplet'] ?? id ?? ''}';
    return [
      for (final x in m.collection('conges').actives)
        if (!{'valide', 'refuse'}.contains(etatValidationRh('conges', x)))
          {'id': x['id'], 'collection': 'conges', 'nature': 'Congé', 'objet': '${x['type'] ?? x['motif'] ?? 'Congé'} — ${agent(x['employeId'])}', 'date': x['debut'] ?? x['dateDebut'] ?? x['date'], 'module': 'RH', 'ecran': 'm10-conges', 'decidable': true},
      for (final x in m.collection('missions').actives)
        if (x['statutMission'] != 'projet' && !{'valide', 'refuse'}.contains(etatValidationRh('missions', x)))
          {'id': x['id'], 'collection': 'missions', 'nature': 'Ordre de mission', 'objet': '${x['objet'] ?? x['destination'] ?? 'Mission'} — ${agent(x['agentId'])}', 'date': x['dateDepart'] ?? x['date'], 'module': 'RH', 'ecran': 'm10-missions', 'decidable': true},
      for (final x in m.collection('notesService').actives)
        if (admStatutNoteCode(x) == 'soumise')
          {'id': x['id'], 'collection': 'notesService', 'nature': 'Note de service', 'objet': '${x['reference']} — ${x['objet'] ?? ''}', 'date': x['dateEffet'], 'module': 'Administration', 'ecran': 'm13-notes-service', 'decidable': true},
      for (final x in m.collection('besoins').actives)
        if (x['etape'] == 'validation_da')
          {'id': x['id'], 'collection': 'besoins', 'nature': 'Bon de besoin', 'objet': '${x['reference'] ?? x['numero'] ?? x['id']} — ${x['service'] ?? ''}', 'date': x['date'], 'module': 'Achats', 'ecran': 'm7-besoins', 'decidable': false},
      for (final x in m.collection('commandes').actives)
        if (x['statutCommande'] == 'attente_validation')
          {'id': x['id'], 'collection': 'commandes', 'nature': 'Bon de commande', 'objet': '${x['reference'] ?? x['numero'] ?? x['id']} — ${x['fournisseur'] ?? ''}', 'date': x['date'], 'module': 'Achats', 'ecran': 'm7-commandes', 'decidable': false},
    ];
  }

  Future<void> _decider(BuildContext ctx, ContexteEcran c, Fiche l, {required bool approuver}) async {
    String? motif;
    if (!approuver) {
      motif = await confirmerAvecMotif(ctx, titre: 'Rejeter : ${l['nature']}', message: '${l['objet']}\nLe motif est obligatoire et transmis au demandeur.', libelleOk: 'Rejeter', dangereux: true);
      if (motif == null || !ctx.mounted) return;
    }
    final m = c.magasin;
    switch (l['collection']) {
      case 'conges' || 'missions':
        final res = rhbPlanningPoste(c).trancher('${l['collection']}', l['id'], approuver ? 'valider' : 'refuser', motif: motif);
        if (!ctx.mounted) return;
        if (res['ok'] == true || res['enAttenteMere'] == true) {
          ToastsSigh.afficher(ctx, res['enAttenteMere'] == true ? 'Décision transmise à la mère, en attente de son application.' : (approuver ? 'Demande validée.' : 'Demande refusée.'),
              type: TypeToast.succes, detail: '${l['objet']}', annuler: res['annuler'] is VoidCallback ? res['annuler'] as VoidCallback : null);
        } else {
          ToastsSigh.afficher(ctx, '${res['motif'] ?? 'Décision refusée.'}', type: TypeToast.erreur, detail: res['geste'] == null ? null : '${res['geste']}');
        }
      case 'notesService':
        final col = m.collection('notesService');
        final n = col.parId(l['id']);
        if (n == null) return;
        final vers = approuver ? 'publiee' : 'brouillon';
        final refus = admRefusTransitionNote(n, vers, direction: gestePeutEcran(c, gesteValiderRefDirection), motif: motif);
        if (refus != null) {
          ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
          return;
        }
        final annuler = col.mettreAJour(n['id'], admTransitionNote(n, vers, par: acteur(c).nom, le: c.aujourdhui, motif: motif));
        if (approuver) {
          m.collection('notifications').inserer({
            'type': 'note_service',
            'poste': 'tous',
            'destinataire': null,
            // F5 (Direction, 09/12/2026) : le nombre seul, jamais le nom de l'agent qui publie ; « Voir » ouvre les notes publiées.
            'libelle': notifCompte(1, 'note de service publiée', 'notes de service publiées'),
            'detail': 'Note ${n['reference']} : ${n['objet']}. Ouvrez « Notes de service » pour la lire et en accuser lecture.',
            'filtreLien': {'nom': 'statutNote', 'valeur': 'publiee'},
            'priorite': 'normale',
            'reference': '${n['reference']}',
            'ecran': 'm13-notes-service',
            'lue': false,
            'creeLe': c.aujourdhui.toIso8601String(),
            'statut': 'actif',
          }, prefixe: 'NOT');
        }
        ToastsSigh.afficher(ctx, approuver ? 'Note signée et publiée.' : 'Note renvoyée au rédacteur.', type: TypeToast.succes, detail: '${n['reference']}', annuler: annuler);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final direction = gestePeutEcran(c, gesteValiderRefDirection);
    bool ouvrable(String e) => c.ouvre?.call(e) ?? true;
    return ListenableBuilder(
        listenable: Listenable.merge([for (final n in _collections) m.collection(n)]),
        builder: (context, _) {
          final lignes = _lignes(m);
          return TableauSigh(
            titre: 'Décisions de la Direction en attente',
            lignes: lignes,
            taillePage: 10,
            nomExport: 'decisions-direction',
            triInitial: 'date',
            messageVide: 'Aucune décision en attente de la Direction.',
            filtres: [
              FiltreTableau(nom: 'nature', libelle: 'Nature', options: [for (final n in {for (final l in lignes) '${l['nature']}'}) OptionChamp(n)]),
            ],
            actionsLigne: (ctx, l) => [
              if (direction && l['decidable'] == true) ...[
                BoutonIcone(icone: LucideIcons.circleCheck, libelle: 'Approuver', onPressed: () => _decider(ctx, c, l, approuver: true)),
                BoutonIcone(icone: LucideIcons.circleX, libelle: 'Rejeter (motif obligatoire)', onPressed: () => _decider(ctx, c, l, approuver: false)),
              ],
              if (ouvrable('${l['ecran']}')) BoutonIcone(icone: LucideIcons.arrowRight, libelle: 'Ouvrir à son écran', onPressed: () => c.aller('${l['ecran']}')),
            ],
            colonnes: [
              ColonneTableau(cle: 'nature', libelle: 'Nature', rendu: (_, l) => BadgeSigh('${l['nature']}', ton: TonSigh.navy)),
              const ColonneTableau(cle: 'objet', libelle: 'Objet'),
              ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (l) => admDateFR(l['date'])),
              const ColonneTableau(cle: 'module', libelle: 'Module'),
              ColonneTableau(
                  cle: 'decidable',
                  libelle: 'Décision',
                  texte: (l) => l['decidable'] == true ? 'Ici' : 'À son écran',
                  rendu: (_, l) => l['decidable'] == true ? const BadgeSigh('Ici', ton: TonSigh.succes) : const BadgeSigh('À son écran', ton: TonSigh.neutre)),
            ],
          );
        });
  }
}
