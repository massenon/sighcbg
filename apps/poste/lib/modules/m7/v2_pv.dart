import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../donnees/visa_service_poste.dart' show visaServiceActif;
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'v2_commun.dart';

/// PROCÈS-VERBAUX DE RÉCEPTION, DEUXIÈME VAGUE (Direction, 06/12/2026) : la COMMISSION de réception (magasinier, surveillant ou pharmacien, comptable), les
/// observations, le PV signé puis validé, le PDF officiel ; pour les réactifs : intégrité, température, péremption suffisante, certificat d'analyse, et le VISA
/// DU BIOLOGISTE, obligatoire avant toute utilisation au laboratoire. Règles : `packages/domaine` (`achats/achats_v2.dart`).

String _date(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '' : dateFR(d);
}

String _s(Object? v) => v is num && v == v.truncate() ? '${v.truncate()}' : '${v ?? ''}';

Map<String, Object?> _commission(Fiche pv) => pv['commission'] is Map ? (pv['commission'] as Map).cast<String, Object?>() : const {};

/// Les champs de la commission, des observations et — pour les réactifs — des contrôles propres. Ils s'ajoutent au formulaire d'origine du PV.
List<ChampDef> champsPvV2(bool reactifs) => [
      const ChampDef.section('Commission de réception'),
      const ChampDef(nom: 'commissionMagasinier', libelle: 'Magasinier', requis: true),
      const ChampDef(nom: 'commissionSurveillant', libelle: 'Surveillant ou pharmacien', requis: true),
      const ChampDef(nom: 'commissionComptable', libelle: 'Comptable', requis: true),
      if (reactifs) ...const [
        ChampDef.section('Contrôles des réactifs'),
        ChampDef(nom: 'integrite', libelle: 'Emballages intègres', type: TypeChamp.case_),
        ChampDef(nom: 'temperatureRelevee', libelle: 'Température relevée à l’arrivée', indicatif: 'ex. 4 °C'),
        ChampDef(nom: 'peremptionSuffisante', libelle: 'Péremption suffisante', type: TypeChamp.case_),
        ChampDef(nom: 'certificatAnalyse', libelle: 'Certificat d’analyse joint', type: TypeChamp.case_),
      ],
      const ChampDef(nom: 'observations', libelle: 'Observations de la commission', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ];

/// La commission PROPOSÉE : lue au personnel (organigramme) — le gestionnaire de stock, le surveillant (à défaut le pharmacien), le comptable. Un poste sans
/// titulaire reste à saisir : aucun nom n'est écrit dans le code.
Map<String, Object?> valeursPvV2(ContexteEcran c, bool reactifs) {
  final personnel = c.magasin.collection('personnel').actives;
  return {
    'commissionMagasinier': paiSignataire(personnel, PaiQualite.gestionnaireStock) ?? '',
    'commissionSurveillant': paiSignataire(personnel, PaiQualite.surveillant) ?? paiSignataire(personnel, PaiQualite.pharmacien) ?? '',
    'commissionComptable': paiSignataire(personnel, PaiQualite.comptable) ?? '',
    if (reactifs) 'integrite': true,
    if (reactifs) 'peremptionSuffisante': true,
  };
}

/// Les compléments à poser sur la fiche qu'`etablirPv` rend. La case « chaîne du froid » d'origine EST la température à l'arrivée (conforme ou hors plage).
Fiche complementPvDepuisSaisie(String nature, Map<String, Object?> v) =>
    achComplementPv(nature: nature, saisie: {...v, if (nature == natureReactifs) 'temperature': v['chaineFroid'] == true ? 'conforme' : 'hors_plage'});

/// LE PDF OFFICIEL d'un PV de cette vague : commission nommée (le nom sous la ligne), contrôles des réactifs, visa du biologiste, « La Direction » — les intitulés
/// se lisent à l'organigramme. (Un PV d'avant garde sa pièce d'origine.)
PieceA4 piecePvV2(Fiche r, {required String nature, required String utilisateur, required DateTime edite, required String reference}) {
  final reactifs = nature == natureReactifs;
  final com = _commission(r);
  final visa = r['visaBiologiste'];
  return PieceA4(
    titre: 'PROCÈS-VERBAL DE RÉCEPTION',
    sousTitre: '${reactifs ? 'Réactifs et consommables de laboratoire' : 'Consommables'} — ${r['reference']}',
    reference: reference,
    utilisateur: utilisateur,
    edite: edite,
    cartouche: [
      ('N° PV', '${r['reference']}'),
      ('Date', _date(r['date'])),
      ('Bon de livraison', '${r['livraisonRef'] ?? ''}'),
      ('Commande', '${r['commandeRef'] ?? '—'}'),
      ('Fournisseur', '${r['fournisseurNom'] ?? '—'}'),
      ('Conclusion', '${r['conclusion']}'),
      ('Statut', achLibelleStatutPv(achStatutPv(r))),
    ],
    blocs: [
      BlocTableau(TableauEtat(colonnes: [
        ColonneEtat(libelle: 'Article', valeur: (l) => l['produit']),
        ColonneEtat(libelle: 'Unité', valeur: (l) => l['unite'] ?? '—'),
        ColonneEtat(libelle: 'Qté commandée', valeur: (l) => _s(l['commandee']), droite: true),
        ColonneEtat(libelle: 'Qté livrée', valeur: (l) => _s(l['livree']), droite: true),
        ColonneEtat(libelle: 'Écart', valeur: (l) => (l['ecart'] ?? 0) == 0 ? '' : _s(l['ecart']), droite: true),
      ], lignes: [
        for (final l in (r['lignes'] as List? ?? const [])) (l as Map).cast<String, Object?>()
      ])),
      if (reactifs) ...[
        BlocTexte('Intégrité des emballages : ${r['integrite'] == true ? 'conforme.' : 'ALTÉRÉE — réserve.'}'),
        BlocTexte(
            'Température à l’arrivée : ${r['temperature'] == 'hors_plage' ? 'HORS PLAGE — réserve majeure' : 'conforme'}${'${r['temperatureRelevee'] ?? ''}'.isEmpty ? '' : ' (relevée : ${r['temperatureRelevee']})'}.'),
        BlocTexte('Péremption : ${r['peremptionSuffisante'] == true ? 'suffisante.' : 'INSUFFISANTE — réserve.'}'),
        BlocTexte('Certificat d’analyse : ${r['certificatAnalyse'] == true ? 'joint.' : 'non joint.'}'),
        BlocTexte(
            visa is Map
                ? 'Visa du biologiste : ${visa['par']}, le ${_date(visa['le'])}. Réactifs utilisables au laboratoire.'
                : 'Visa du biologiste : EN ATTENTE — ces réactifs ne s’utilisent pas au laboratoire avant le visa.',
            gras: true),
      ],
      if ('${r['reserves'] ?? ''}'.isNotEmpty) BlocTexte('Réserves : ${r['reserves']}'),
      if ('${r['observations'] ?? ''}'.isNotEmpty) BlocTexte('Observations de la commission : ${r['observations']}'),
      const BlocTexte('Le présent procès-verbal est établi contradictoirement par la commission de réception de la clinique et le représentant du fournisseur.', italique: true),
    ],
    // Le NOM de chaque membre est celui que le PV a enregistré (nom figé, sous la ligne) ; l'intitulé du poste se lit à l'organigramme.
    signatures: [
      Signature('Le Magasinier', nom: '${com['magasinier'] ?? ''}', qualite: PaiQualite.gestionnaireStock, nomFige: true),
      Signature('Le Surveillant / Le Pharmacien', nom: '${com['surveillant'] ?? ''}'),
      Signature('Le Comptable', nom: '${com['comptable'] ?? ''}', qualite: PaiQualite.comptable, nomFige: true),
      if (reactifs) Signature('Le Biologiste', nom: visa is Map ? '${visa['par']}' : '', qualite: PaiQualite.laborantin, nomFige: true, mention: 'Visa'),
      const Signature('La Direction', qualite: PaiQualite.daf, mention: 'Validation'),
      Signature('Le représentant du fournisseur', nom: '${r['representantFournisseur'] ?? ''}'),
    ],
  );
}

/// Ce que le tiroir ajoute pour un PV de cette vague : statut, commission, contrôles des réactifs, visa.
List<(String, Object?)> pairesPvV2(Fiche r, String nature) {
  final com = _commission(r);
  final visa = r['visaBiologiste'];
  final refus = achRefusUtilisationReactifs(r);
  return [
    ('Statut', BadgeSigh(achLibelleStatutPv(achStatutPv(r)), ton: achStatutPv(r) == 'valide' ? TonSigh.succes : (achStatutPv(r) == 'signe' ? TonSigh.info : TonSigh.neutre))),
    if (com.isNotEmpty) ('Commission', [com['magasinier'], com['surveillant'], com['comptable']].where((x) => '${x ?? ''}'.isNotEmpty).join(', ')),
    if (r['signePar'] != null) ('Signé', 'le ${_date(r['signeLe'])} — enregistré par ${r['signePar']}'),
    if (r['validePar'] != null) ('Validé', 'le ${_date(r['valideLe'])} par ${r['validePar']}'),
    if (nature == natureReactifs && r['temperature'] != null) ...[
      ('Emballages', r['integrite'] == true ? 'Intègres' : 'ALTÉRÉS'),
      ('Température à l’arrivée', '${r['temperature'] == 'hors_plage' ? 'HORS PLAGE' : 'Conforme'}${'${r['temperatureRelevee'] ?? ''}'.isEmpty ? '' : ' (${r['temperatureRelevee']})'}'),
      ('Péremption', r['peremptionSuffisante'] == true ? 'Suffisante' : 'INSUFFISANTE'),
      ('Certificat d’analyse', r['certificatAnalyse'] == true ? 'Joint' : 'Non joint'),
    ],
    if (nature == natureReactifs)
      (
        'Visa du biologiste',
        visa is Map
            ? BadgeSigh('Visé par ${visa['par']} le ${_date(visa['le'])}', ton: TonSigh.succes)
            : BadgeSigh(refus?.code == 'REACTIFS_NON_CONFORMES' ? 'Non conforme : aucun visa' : 'En attente — non utilisables au laboratoire', ton: TonSigh.danger)
      ),
    if ('${r['observations'] ?? ''}'.isNotEmpty) ('Observations', r['observations']),
  ];
}

void _appliquer(BuildContext ctx, Fiche pv, Fiche Function(ContexteEcran c) patch, String message) {
  final c = ContexteEcran.of(ctx);
  final Fiche p;
  try {
    p = patch(c);
  } on AchRefus catch (e) {
    refuserAch(ctx, e);
    return;
  }
  final annuler = c.magasin.collection('pvReceptions').mettreAJour(pv['id'], p);
  ToastsSigh.afficher(ctx, message, type: TypeToast.succes, annuler: annuler);
}

/// « Marquer signé » : la commission a signé le PV imprimé.
void signerPv(BuildContext ctx, Fiche pv) =>
    _appliquer(ctx, pv, (c) => achSignerPv(pv, par: acteur(c).nom, le: iso(c.aujourdhui)), 'PV ${pv['reference']} signé par la commission.');

/// « Valider » : le geste réservé « Valider les achats » (d'origine : la Direction) ; absent pour les autres rôles.
/// LE VISA TECHNIQUE (Direction, 07/12/2026) : visa des chefs de service activé, un PV de RÉACTIFS ne se valide pas sans le visa du biologiste (refus nommé).
void validerPv(BuildContext ctx, Fiche pv, {String nature = ''}) => _appliquer(ctx, pv, (c) {
      if (nature == natureReactifs && pv['visaBiologiste'] is! Map && visaServiceActif(c.magasin, c.aujourdhui)) {
        throw AchRefus('VISA_BIOLOGISTE_REQUIS', 'Le visa technique du biologiste est requis avant la validation de la Direction (visa des chefs de service activé).',
            'Faire viser le PV par le biologiste, puis le valider.');
      }
      return achValiderPv(pv, par: acteur(c).nom, le: iso(c.aujourdhui));
    }, 'PV ${pv['reference']} validé par la Direction.');

/// « Visa du biologiste » : le geste réservé du validateur du laboratoire (d'origine : le biologiste médical) ; le visa porte le nom de l'agent de la session.
void viserPv(BuildContext ctx, Fiche pv) => _appliquer(ctx, pv, (c) => achViserPvReactifs(pv, biologiste: acteur(c).nom, le: iso(c.aujourdhui)),
    'PV ${pv['reference']} visé : les réactifs sont utilisables au laboratoire.');

/// Qui VALIDE un PV (geste « Valider les achats ») et qui le VISE (geste du validateur du laboratoire) : lus à la matrice des gestes réservés, jamais un rôle écrit ici.
bool peutValiderPv(ContexteEcran c) => gestePeutEcran(c, gesteValiderAchats);
bool peutViserPv(ContexteEcran c) => gestePeutEcran(c, gesteValiderRefLabo);

/// Les gestes de ligne d'un PV de cette vague (chacun absent hors de son état ou sans son droit).
List<Widget> actionsPvV2(BuildContext ctx, ContexteEcran c, Fiche r, String nature) => [
      if (c.droit.editer && r['commission'] is Map && achStatutPv(r) == 'etabli')
        BoutonIcone(icone: LucideIcons.penLine, libelle: 'Marquer signé', onPressed: () => signerPv(ctx, r)),
      if (peutValiderPv(c) && achStatutPv(r) == 'signe') BoutonIcone(icone: LucideIcons.shieldCheck, libelle: 'Valider le PV (Direction)', onPressed: () => validerPv(ctx, r, nature: nature)),
      if (nature == natureReactifs && peutViserPv(c) && r['visaBiologiste'] is! Map && r['conclusion'] != conclusionNonConforme)
        BoutonIcone(icone: LucideIcons.stamp, libelle: 'Apposer le visa du biologiste', onPressed: () => viserPv(ctx, r)),
    ];
