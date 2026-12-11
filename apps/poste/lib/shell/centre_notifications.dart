import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import '../core/service_parametres.dart';

import '../core/donnees_navigation.dart';
import '../donnees/installation_poste.dart';
import '../donnees/magasin.dart';
import '../kit/tableau.dart' show FiltreDeLien;
import 'recherche_globale.dart' show ecranOuvertAuRole;

/// Le MOTEUR DE NOTIFICATIONS du poste (`SIGH.notifications` de la maquette, `notifications.js`). Il AFFICHE, il ne DÉCIDE pas : chaque source lit ce que
/// les modules ont déjà déterminé (un article sous son seuil, un lot périmé, une échéance dépassée, une facture rejetée, un bon à valider), le moteur
/// ROUTE par poste et par droits, REGROUPE au-delà de trois alertes de même nature et PRIORISE. Le jour où un seuil change dans le module, ce fichier
/// n'a rien à changer.
///
/// Trois règles tenues ici :
///  - une alerte ne mène jamais à un écran interdit au profil (RG-13) : la matrice en force (droits à chaud et activités fermées comprises) filtre ;
///  - ENTENDRE N'EST PAS TRAITER : une alerte acquittée sort du badge mais RESTE au centre tant que sa cause dure ;
///  - JAMAIS de donnée médicale dans le message d'une alerte : le détail vit derrière les permissions de l'écran visé.
class AlerteNotif {
  const AlerteNotif({
    required this.cle,
    required this.source,
    required this.categorie,
    required this.domaine,
    required this.priorite,
    required this.titre,
    required this.detail,
    this.lien,
    this.postes,
    this.acquitteeLe,
    this.groupe = false,
    this.membres = const [],
    this.nombre = 1,
    this.filtreLien,
  });
  final String cle, source, categorie, domaine, priorite, titre, detail;
  final String? lien;
  final List<String>? postes;
  final String? acquitteeLe;
  final bool groupe;
  final List<String> membres;
  final int nombre;

  /// Le filtre (nom, valeur) que « Voir » pose sur le tableau de l'écran [lien] (Direction, 08/12/2026) : la notification dit un COMPTE, la liste filtrée dit qui et quoi.
  final (String, String)? filtreLien;
  bool get acquittee => acquitteeLe != null;

  AlerteNotif avecAcquittement(String? quand) => AlerteNotif(
      cle: cle,
      source: source,
      categorie: categorie,
      domaine: domaine,
      priorite: priorite,
      titre: titre,
      detail: detail,
      lien: lien,
      postes: postes,
      acquitteeLe: quand,
      groupe: groupe,
      membres: membres,
      nombre: nombre,
      filtreLien: filtreLien);
}

/// « Voir » : pose le filtre de la notification sur l'écran visé (s'il en porte un), puis l'écran s'ouvre par `aller`. Appelé par le centre et par la file d'alertes.
void preparerVoir(AlerteNotif n) {
  final f = n.filtreLien;
  if (f != null && n.lien != null) FiltreDeLien.poser(n.lien!, f.$1, f.$2);
}

/// Le filtre « agents à compléter » de la liste du personnel (`m10-personnel`) : celui qu'ouvre « Voir » de « Les choses à renseigner ».
const filtrePersonnelARenseigner = ('aRenseigner', 'a_completer');

/// Rang d'une priorité : le plus grave d'abord, c'est l'ordre dans lequel on veut les lire.
int rangPriorite(String p) => switch (p) { 'critique' => 0, 'important' => 1, _ => 2 };

/// Libellé d'une priorité (`PRIORITES[x].label`).
String libellePriorite(String p) => switch (p) { 'critique' => 'Critique', 'important' => 'Important', _ => 'Information' };

/// Le NIVEAU réglé au paramétrage des notifications (Configuration, finitions du 07/12/2026) pour l'événement de cette source, à la date ; `null` : la source décide (défaut).
String? _prioriteReglee(Magasin m, String source, DateTime auj) {
  final evt = evenementNotificationDeSource[source];
  if (evt == null) return null;
  final f = m.collection('reglages').actives.where((x) => x['id'] == idReglageClassementNotifications).firstOrNull;
  return prioriteDuNiveau(classementNotification(f?['valeur'], evt, iso(auj))['niveau']);
}

/// Au-delà de ce nombre d'alertes de même nature et de même priorité (trois en attente, paramètre `notifications.seuilRegroupement`), c'est le NOMBRE qui informe : en dessous,
/// nommer l'article rend service.
int seuilRegroupement(Magasin m, DateTime auj) => seuilClinique(m, 'notifications.seuilRegroupement', auj);

/// Les POSTES de notification (`POSTES_NOTIF`) sont tenus par des GESTES RÉSERVÉS de la fiche de rôle (Direction de Baguidi, 16/11/2026 : la caisse et le stock ; compléments du
/// 16/11/2026 : tous les autres postes) — l'origine de chaque geste reprend la liste d'avant, une fiche de rôle accorde ou retire, et AUCUNE liste de rôles n'est écrite ici. La table
/// « poste → geste » n'est plus écrite ici non plus : c'est le RÉGLAGE de clinique `notifications.routagePostes` (lot « destinataires des notifications », 17/11/2026), lu par [routagePostes].
/// Un poste écrit `geste:<id>` est routé vers les rôles qui détiennent ce geste : c'est ainsi que l'alerte « prix d'achat à fixer » va à qui fixe le prix d'achat
/// (`tarif_proposer_achat`), lu dans la matrice.

/// Les rôles d'un poste qui n'est tenu par aucun geste. `null` = tout le monde (« tous » ou poste non précisé) ; un poste inconnu est lu comme un rôle (le poste EST alors
/// l'identifiant du rôle destinataire, écrit par le moteur qui notifie — jamais une liste de ce fichier).
List<String>? _rolesDuPoste(Object? poste, Map<String, String> routage) {
  if (!_v(poste) || poste == 'tous') return null;
  final p = '$poste';
  if (gesteDuPosteRoute(p, routage) != null || ecranDuPosteEditeurs(p) != null) return null;
  return [p];
}

/// L'écran où se traite chaque type de notification de poste (`LIENS_NOTIF`).
const _liensNotif = <String, String>{
  'demande_imagerie': 'm2-imagerie-demandes',
  'prescription_soins': 'm2-salle-soins',
  'resultat_disponible': 'm5-resultats',
  'resultat_rectifie': 'm5-resultats',
  'valeur_critique': 'm5-resultats',
  'cloture': 'm12-cloture',
};

/// `PR.notifier` écrit « haute » ou « normale » ; le moteur raisonne en critique, important, information.
String _prioriteDePoste(Fiche n) {
  final p = n['priorite'];
  if (p == 'critique' || p == 'important' || p == 'information') return '$p';
  if (p == 'haute' || n['ton'] == 'danger') return 'critique';
  return 'information';
}

/// Libellés des lignes groupées : [intitulé après le nombre, détail].
const _libellesGroupe = <String, (String, String)>{
  'stock_seuil': ('article(s) sous leur seuil d’alerte', 'Établir un bon de commande, validation de la Direction requise.'),
  'lots_peremption': ('lot(s) périmés ou proches de la péremption', 'Appliquer le principe FEFO et déclarer les pertes constatées.'),
  'mecef_rejet': ('facture(s) rejetée(s) par la MECeF', 'Corriger puis réémettre auprès de l’administration fiscale.'),
  'echeance_fiscale': ('échéance(s) fiscale(s) dépassée(s)', 'Une pénalité court sur chacune. Déclarer et payer.'),
  'echeance_proche': ('paiement(s) fiscal(aux) ou social(aux) proche(s)', 'Préparer le règlement avant la date : la date en vigueur est celle des Obligations et règles.'),
  'echeance_declaration': ('déclaration(s) fiscale(s) à préparer', 'Une déclaration précède le paiement.'),
  'creance_agee': ('créance(s) assureur en souffrance', 'Relancer chaque compagnie : ces créances pèsent sur le besoin en fonds de roulement.'),
  'labo_a_traiter': ('analyse(s) réglée(s), prélèvement à faire', 'Les patients ont payé : ils peuvent être appelés en salle de prélèvement.'),
  'labo_a_saisir': ('échantillon(s) reçu(s), résultat à saisir', 'Le prescripteur ne verra rien tant que le résultat n’est pas validé.'),
  'a_valider_besoins': ('bon(s) de besoins à valider', 'Arbitrer chaque bon : validé, complément demandé ou rejeté avec son motif.'),
  'a_valider_ecritures': ('pièce(s) comptable(s) en brouillon', 'Contrôler l’équilibre puis valider.'),
  'pair_conflits': ('champ(s) modifié(s) en même temps sur deux postes', 'Deux valeurs coexistent, la plus récente est retenue provisoirement : la personne habilitée tranche.'),
  'poste': ('notification(s) de poste', 'À consulter dans les écrans concernés.'),
};

bool _v(Object? x) => !(x == null || x == false || x == '' || (x is num && x == 0));
String _ou(Object? a, Object? b) => _v(a) ? '$a' : '$b';
num? _num(Object? x) => x is num ? x : (x is String ? num.tryParse(x) : null);
String _entier(num x) => x == x.roundToDouble() ? '${x.toInt()}' : '$x';

/// Empreinte STABLE (FNV-1a 32 bits) : la clé d'une alerte « à renseigner » change quand ce qui manque change (un acquittement ne cache pas un manque nouveau).
String _empreinte(String t) {
  var h = 0x811c9dc5;
  for (final c in t.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16);
}

class _Ligne {
  const _Ligne(this.cle, this.priorite, this.titre, this.detail, this.lien, this.postes, {this.geste, this.ecranEdite, this.filtreLien});
  final String cle, priorite, titre, detail;
  final String? lien;
  final List<String>? postes;

  /// Le filtre que « Voir » pose sur l'écran [lien] (voir [AlerteNotif.filtreLien]).
  final (String, String)? filtreLien;

  /// Le GESTE RÉSERVÉ qui route la ligne (en plus des postes et de l'écran) : seuls les rôles qui le détiennent, dans la matrice en force, la reçoivent.
  final String? geste;

  /// L'écran dont le droit de MODIFIER route la ligne (poste `editeurs:<écran>`, 16/11/2026, §7) : seuls les rôles qui peuvent modifier cet écran dans la matrice en force la
  /// reçoivent (l'alerte « prix manquant » : « Tarifs et prix » ou « Référentiel produits »), jamais une liste de rôles.
  final String? ecranEdite;
}

class _Source {
  const _Source(this.code, this.categorie, this.domaine, this.lire);
  final String code, categorie, domaine;
  final List<_Ligne> Function(Magasin m, DateTime auj) lire;
}

/// Les rappels d'échéance d'un [niveau] (`retard`, `proche`, `declaration`), lus aux échéances qui existent à l'installation.
List<_Ligne> _rappels(Magasin m, DateTime auj, String niveau) => [
      for (final r in cfbRappelsEcheances(m.collection('echeancesFiscales').actives,
          installation: dateInstallationPoste(m), aujourdhui: auj, seuils: seuilsEcheance(m, auj)))
        if (r.niveau == niveau)
          _Ligne('fisc:${niveau == 'retard' ? '' : '$niveau:'}${r.cle}', niveau == 'retard' ? 'critique' : (niveau == 'proche' ? 'important' : 'information'), r.titre, r.detail,
              'm12-echeances', null,
              geste: gesteAlertesEcheancesFiscales),
    ];

final List<_Source> _sources = [
  _Source('stock_seuil', 'metier', 'Stock', (m, auj) => [
        for (final p in m.collection('produits').actives)
          if (p['seuilAlerte'] != null && (_num(p['stock']) ?? 0) <= (_num(p['seuilAlerte']) ?? 0))
            _Ligne(
                'stock:${p['id']}',
                (_num(p['stock']) ?? 0) <= 0 ? 'critique' : 'important',
                '${p['designation']} : ${nombre(p['stock'])} en stock',
                'Seuil d’alerte fixé à ${nombre(p['seuilAlerte'])}. Établir un bon de commande, validation de la Direction requise.',
                'm6-alertes',
                null,
                geste: gesteAlertesSeuilStock),
      ]),
  _Source('lots_peremption', 'metier', 'Pharmacie', (m, auj) => [
        for (final l in lotsAvecStatutAJour(m, auj))
          if (l['statut'] == 'perime' || l['statut'] == 'alerte')
            _Ligne(
                'lot:${l['id']}',
                l['statut'] == 'perime' ? 'critique' : 'important',
                l['statut'] == 'perime' ? 'Lot périmé : ${_ou(l['produit'], l['numero'])}' : 'Péremption proche : ${_ou(l['produit'], l['numero'])}',
                l['statut'] == 'perime' ? 'À sortir du rayon et à déclarer en perte.' : 'Appliquer le principe FEFO.',
                'm6-lots',
                null,
                geste: gesteAlertesPeremption),
      ]),
  _Source('mecef_rejet', 'metier', 'Facturation', (m, auj) => [
        for (final f in m.collection('factures').actives)
          if (f['statutMecef'] == 'rejete')
            _Ligne('mecef:${f['id']}', 'important', 'Facture ${_ou(f['numero'], f['id'])} rejetée par la MECeF',
                'Corriger puis réémettre auprès de l’administration fiscale.', 'mecef-transmission', null,
                geste: gesteAlertesMecefRejet),
      ]),
  // LES ÉCHÉANCES FISCALES ET DE PAIEMENT (Direction, 21/11/2026) : aucune date n'est écrite ici. Les rappels sont CALCULÉS à chaque lecture depuis les échéances de la base
  // (elles-mêmes engendrées par les règles de périodicité des obligations, à partir de la date d'installation) et les délais des Paramètres. Une obligation modifiée (l'AIB par
  // exemple) régénère ses échéances : le rappel prend la nouvelle date, ou disparaît si la date n'est plus proche ; un paiement validé le retire. Les périodes antérieures à
  // l'installation n'existent pas.
  _Source('echeance_fiscale', 'metier', 'Comptabilité', (m, auj) => _rappels(m, auj, 'retard')),
  _Source('echeance_proche', 'metier', 'Comptabilité', (m, auj) => _rappels(m, auj, 'proche')),
  _Source('echeance_declaration', 'metier', 'Comptabilité', (m, auj) => _rappels(m, auj, 'declaration')),
  _Source('creance_agee', 'metier', 'Recouvrement', (m, auj) {
    // La source ROUTE, elle ne décide pas du seuil : il vit dans `objectifsPilotage`, où la Direction le règle.
    // Relevé du 07/12/2026 : le reste dû RÉEL des compagnies (règlements et rejets clôturés déduits), pas la part assureur brute.
    final alertes = cpcAlertesRecouvrement(
        factures: m.collection('factures').actives, objectifs: m.collection('objectifsPilotage').actives, auj: auj, meres: m.collection('facturesMere').actives);
    return [
      for (final a in alertes)
        _Ligne(
            'creance:${a.assureur}',
            a.jours > a.seuil * 1.5 ? 'critique' : 'important',
            '${_nomAssureur(m, a.assureur)} : ${money(a.montant, avecDevise: false)} en souffrance',
            '${nombre(a.nb)} facture(s), jusqu’à ${a.jours} jours d’ancienneté (seuil retenu : ${_entier(a.seuil)} jours). Cette créance pèse sur le besoin en fonds de roulement.',
            'm9-relances',
            null,
            geste: gesteAlertesCreances),
    ];
  }),
  // LES CHOSES À RENSEIGNER (Direction, 23/11/2026) : un agent sans catégorie, sans numéro CNSS (ou sans date d'embauche, sans salaire) reste « à renseigner » ET une notification
  // le signale tant que ça manque ; elle se met à jour à chaque saisie et disparaît quand tout est renseigné. Elle va aux rôles qui peuvent MODIFIER la fiche du
  // personnel (droit d'édition de l'écran, jamais une liste de rôles). Direction, 08/12/2026 : JAMAIS de liste nominative dans une notification — le texte ne porte que
  // le COMPTE ; « Voir » ouvre la liste du personnel filtrée sur les agents à compléter (qui et quoi). Recalculée à chaque collecte : rien n'est stocké, l'ancien texte ne survit pas.
  _Source('personnel_a_renseigner', 'metier', 'Personnel', (m, auj) {
    final manques = rhaChosesARenseigner(m.collection('personnel').actives);
    if (manques.isEmpty) return const [];
    final n = manques.length;
    return [
      _Ligne(
          'rh:a_renseigner:${_empreinte([for (final x in manques) '${x.agent['id']}=${x.manques.join(',')}'].join('|'))}',
          'information',
          'Les choses à renseigner',
          '${nombre(n)} agent${n > 1 ? 's' : ''} à compléter',
          'm10-personnel',
          null,
          ecranEdite: 'm10-personnel',
          filtreLien: filtrePersonnelARenseigner),
    ];
  }),
  _Source('labo_a_traiter', 'metier', 'Laboratoire', (m, auj) => [
        for (final d in m.collection('demandesAnalyses').actives)
          if (laboAPrelever(d))
            _Ligne('labo-prel:${d['id']}', 'important', 'Analyse réglée, prélèvement à faire',
                '${_ou(d['analyse'], 'Analyse')} : le patient a payé, il peut être appelé.', 'm5-prelevement', null,
                geste: gesteAlertesLaboratoire),
      ]),
  _Source('labo_a_saisir', 'metier', 'Laboratoire', (m, auj) => [
        for (final d in m.collection('demandesAnalyses').actives)
          if (laboASaisir(d))
            _Ligne('labo-saisie:${d['id']}', 'information', 'Échantillon reçu, résultat à saisir',
                '${_ou(d['analyse'], 'Analyse')} : reçu le ${_dateFr(d['recuLaboLe'])}.', 'm5-resultats', null,
                geste: gesteAlertesLaboratoire),
      ]),
  _Source('a_valider_besoins', 'metier', 'À valider', (m, auj) => [
        for (final b in m.collection('besoins').actives)
          if (b['etape'] == 'soumis' || b['etape'] == 'validation_da')
            _Ligne(
                'besoin:${b['id']}',
                'important',
                'Bon de besoins à valider${_v(b['reference']) ? ' : ${b['reference']}' : ''}',
                '${_ou(b['service'], 'Service')}${_v(b['motif']) ? ' : ${b['motif']}' : ''}. La validation est un geste de la Direction.',
                'm7-besoins',
                null,
                geste: gesteAlertesBesoinsAValider),
      ]),
  _Source('a_valider_ecritures', 'metier', 'À valider', (m, auj) {
    // Une PIÈCE comptable en brouillon (deux lignes de même numéro) compte pour une : le comptable valide des pièces, pas des lignes (RG-10).
    final vues = <String>{};
    final out = <_Ligne>[];
    for (final e in m.collection('ecritures').actives) {
      if (e['statut'] != 'brouillon') continue;
      final k = _ou(e['numero'], _ou(e['pieceNumero'], e['id']));
      if (!vues.add(k)) continue;
      out.add(_Ligne('ecr:$k', 'information', 'Pièce comptable en brouillon : $k', '${_ou(e['libelle'], 'Écriture')}. La validation comptable reste un geste humain.',
          'm12-ecritures', null,
          geste: gesteAlertesEcrituresBrouillon));
    }
    return out;
  }),
  // E2143 (arbitrage du 04/11/2026) : un doublon détecté par la synchronisation n'est JAMAIS corrigé en silence (RG-01, pièce émise intouchable) ; il est
  // signalé à ceux qui tranchent, avec le nom de l'objet et l'écran où il se traite.
  _Source('sync_a_arbitrer', 'metier', 'Synchronisation', (m, auj) {
    // Routé par le geste réservé `alertes_doublons_sync` (origine : la Direction, le Comptable, l'administrateur), jamais par une liste de rôles.
    List<_Ligne> par(String col, String marqueur, String prefixe, String titre, String detail, String lien, String Function(Map<String, Object?>) nom, [String priorite = 'important']) => [
          for (final f in m.collection(col).actives)
            // Un marqueur vaut vrai OU porte la liste de ce qui est en double (rangs de lignes, identifiants de lignes payables) : une liste vide n'alerte pas.
            if (f[marqueur] == true || (f[marqueur] is List && (f[marqueur] as List).isNotEmpty))
              _Ligne('$prefixe:${f['id']}', priorite, '$titre : ${nom(f)}', detail, lien, null, geste: gesteAlertesDoublonsSync),
        ];
    String ou(Object? a, Object? b) => '${a ?? b ?? ''}';
    return [
      ...par('patients', 'codeEnDoublon', 'dbl-pat', 'Dossier en doublon', 'Deux dossiers portent le même code patient. Le code n’est jamais renuméroté : la Direction décide du dossier à conserver ou à fusionner.', 'm1-patients', (f) => ou(f['code'], f['id'])),
      ...par('factures', 'numeroEnDoublon', 'dbl-fac', 'Facture au numéro en double', 'Une pièce émise ne se réécrit pas : régler par avoir et réémission, ou justifier par écrit.', 'm8-factures', (f) => ou(f['numero'], f['id'])),
      ...par('factures', 'encaissementEnDoublon', 'dbl-enc', 'Encaissement en double', 'La même ligne a été encaissée par deux guichets : vérifier la caisse et rembourser par avoir si besoin.', 'm8-factures', (f) => ou(f['numero'], f['id']), 'critique'),
      // Délivrance ligne par ligne (16/11/2026) : deux postes HORS LIGNE ont délivré la même ligne d'ordonnance ; les deux sorties de stock ont eu lieu (RG-03 les
      // compte toutes les deux). Rien n'est corrigé en silence : la pharmacie vérifie la remise (retour de produit ou régularisation par inventaire).
      ...par('ordonnances', 'delivranceEnDoublon', 'dbl-del', 'Délivrance en double', 'La même ligne d’ordonnance a été délivrée par deux postes hors ligne : deux sorties de stock ont eu lieu. Vérifier la remise au patient (retour du produit par un mouvement d’entrée justifié, ou régularisation par inventaire).', 'm6-dispensation', (f) => ou(f['numero'], f['id']), 'critique'),
      ...par('avoirs', 'numeroEnDoublon', 'dbl-avo', 'Avoir au numéro en double', 'Une pièce émise ne se réécrit pas : la Direction tranche.', 'm8-facture-avoir', (f) => ou(f['numero'], f['id'])),
      ...par('ecritures', 'numeroEnDoublon', 'dbl-ecr', 'Écriture au numéro en double', 'Une pièce comptable ne se renumérote pas : le comptable tranche.', 'm12-ecritures', (f) => ou(f['numero'], f['id'])),
      ...par('admissions', 'litEnConflit', 'dbl-lit', 'Lit en conflit', 'Deux admissions actives sur le même lit : transférer l’un des patients.', 'm3-admissions', (f) => ou(f['lit'], f['id']), 'critique'),
      // 16/11/2026 : deux couvertures OUVERTES pour un même patient (deux fileuls hors ligne). La DAF arbitre (clore l'une des deux, avec motif) ; en attendant, la prise en charge lit celle
      // dont le début est le plus récent. Une ligne par patient, jamais bloquante.
      for (final g in assCouverturesEnConflit([for (final f in m.collection('couverturesAssurance').actives) if (f['couvertureEnConflit'] == true) f]))
        _Ligne('dbl-cov:${g.first['patientId']}', 'important', 'Conflit de couverture à arbitrer : ${ou(g.first['patientCode'], g.first['patient'])}',
            'Deux couvertures sont ouvertes pour le même patient (${assLibelleConflitCouverture(g)}). La plus récente s’applique en attendant ; la Direction clôt l’une des deux, avec un motif, au centre des validations.',
            'adm-validations', null,
            geste: gesteConflitsTrancher),
      ...par('produits', 'stockNegatifDetecte', 'dbl-stk', 'Stock négatif détecté', 'Deux postes ont sorti le dernier exemplaire hors ligne : régulariser par un inventaire.', 'm6-stock-detail', (f) => ou(f['designation'], f['id']), 'critique'),
    ];
  }),
  // LE PLAN DE TRAVAIL ANNUEL (lot PTA, 17/11/2026) : une action NON TERMINÉE d'un plan EN VIGUEUR dont la période est échue depuis plus que le seuil réglé (paramètre de clinique, lu à la
  // date de réglage de son exercice). UNE ligne par action (sa clé est l'action : jamais de doublon), routée par le geste réservé `alertes_pta_retard` (les responsables du suivi, lus
  // dans la matrice), jamais par une liste de rôles. Elle disparaît d'elle-même quand l'action est terminée ou que le seuil est relevé.
  _Source('pta_retard', 'metier', 'Plan de travail annuel', (m, auj) {
    final p = serviceParametres(m, auteur: () => 'lecture');
    final exos = m.collection('exercices').toutes;
    final etats = m.collection(ptaCollectionEtats).toutes;
    final retards = ptaActionsEnRetard(
        plans: m.collection(ptaCollectionPlans).toutes,
        actions: m.collection(ptaCollectionActions).toutes,
        etats: etats,
        auj: auj,
        seuil: (annee) => ptaSeuilDe(p.valeur(ptaCleSeuilRetard, parametreDateIso(ptaDateReglage(ptaExercice(exos, annee), auj)))));
    return [
      for (final r in retards)
        _Ligne(
            'pta:${r.action['idSync'] ?? r.action['id']}',
            'important',
            'Action du plan en retard : ${_ou(r.action['reference'], '')} ${_ou(r.action['action'], '')}'.trim(),
            'Période échue depuis ${r.jours} jours (exercice ${r.annee}), état « ${ptaLibelleEtat(r.action['etat'], etats)} ». Responsable : ${_ou(r.action['responsable'], 'non désigné')}.',
            'm13-plan-annuel',
            null,
            geste: gesteAlertesPtaRetard),
    ];
  }),
  // ADR-0006 (D2) : un champ écrit en même temps par deux postes reste MARQUÉ jusqu'à ce que la personne habilitée tranche ; le moteur pair recopie ces
  // conflits dans la collection locale `conflitsPair` (jamais synchronisée) et ils s'annoncent à l'ouverture, avec le son, comme toute alerte importante.
  _Source('pair_conflits', 'metier', 'Échanges entre postes', (m, auj) => [
        for (final c in m.collection('conflitsPair').actives)
          _Ligne('pair:${c['collection']}:${c['fiche']}:${c['champ']}', 'important',
              'Conflit à trancher : ${_ou(c['libelle'], '${c['collection']} / ${c['champ']}')}',
              'Valeurs en présence : ${_ou(c['valeurs'], '')}. Le conflit reste marqué tant que la Direction ne tranche pas.',
              _v(c['ecran']) ? '${c['ecran']}' : 'pair-trancher', null,
              geste: gesteConflitsTrancher),
      ]),
  _Source('poste', 'metier', 'Poste', (m, auj) {
    // Le routage « poste → geste » est un RÉGLAGE de clinique, relu à chaque collecte : une décision de la Direction vaut au repeint suivant.
    final routage = routagePostes(m, auj);
    return [
      // Notifications de POSTE, écrites par le moteur transactionnel : elles s'adressent à un poste, pas à une personne.
      for (final n in m.collection('notifications').actives)
        if (!_v(n['lue']))
          _Ligne(
              'notif:${n['id']}',
              _prioriteDePoste(n),
              _ou(n['titre'], _ou(n['libelle'], _ou(n['message'], 'Notification'))),
              _ou(n['detail'], _v(n['message']) ? n['message'] : ''),
              _v(n['ecran']) ? '${n['ecran']}' : _liensNotif['${n['type']}'],
              _rolesDuPoste(n['poste'], routage),
              geste: gesteDuPosteRoute(n['poste'], routage),
              ecranEdite: ecranDuPosteEditeurs(n['poste']),
              // Le filtre que « Voir » pose sur l'écran (VD-17, 08/12/2026) : une notification qui ne nomme personne mène à la liste filtrée.
              filtreLien: n['filtreLien'] is Map && _v((n['filtreLien'] as Map)['nom']) && _v((n['filtreLien'] as Map)['valeur'])
                  ? ('${(n['filtreLien'] as Map)['nom']}', '${(n['filtreLien'] as Map)['valeur']}')
                  : null),
    ];
  }),
];

String _dateFr(Object? v) {
  final d = DateTime.tryParse('$v');
  return d == null ? '$v' : dateFR(d);
}

String _nomAssureur(Magasin m, String code) {
  for (final a in m.collection('assureurs').actives) {
    if (a['code'] == code) return '${a['nom']}';
  }
  return code;
}

/// Le centre de notifications d'un POSTE : collecte, routage, regroupement, acquittement. Il se tient à jour tout seul : toute écriture dans une
/// collection qu'il lit le notifie, et la cloche suit.
class CentreNotifications extends ChangeNotifier {
  CentreNotifications({
    required this.magasin,
    required this.donnees,
    required this.role,
    DateTime Function()? horloge,
    this.audioDisponible,
  }) : _horloge = horloge ?? DateTime.now {
    _ecoute = Listenable.merge([for (final n in collectionsLues) magasin.collection(n)])..addListener(notifyListeners);
  }

  /// Les collections que les sources lisent : leur écriture fait repeindre la cloche.
  static const collectionsLues = [
    'produits',
    'lots',
    'factures',
    'echeancesFiscales',
    colInstallation,
    'objectifsPilotage',
    'demandesAnalyses',
    'besoins',
    'ecritures',
    'patients',
    'avoirs',
    'assureurs',
    'admissions',
    'couverturesAssurance',
    'notifications',
    'reglages',
    'rbac',
    // Lot PTA (17/11/2026) : les alertes de retard du plan de travail annuel.
    'planAnnuel',
    'plansTravail',
    'ptaEtats',
    'parametres',
  ];

  final Magasin magasin;

  /// Données de navigation EN FORCE (droits à chaud, activités fermées) : relues à chaque collecte.
  final DonneesNavigation Function() donnees;

  /// Le rôle connecté.
  final String Function() role;
  final DateTime Function() _horloge;

  /// Le canal sonore est-il disponible sur ce poste ? `null` : non vérifié, aucune notification système.
  final bool Function()? audioDisponible;
  late final Listenable _ecoute;

  static const _idAcquittees = 'notificationsAcquittees';

  Map<String, String> acquittees() {
    final f = magasin.collection('reglages').actives.where((x) => x['id'] == _idAcquittees).firstOrNull;
    final v = f?['valeur'];
    return v is Map ? {for (final e in v.entries) '${e.key}': '${e.value}'} : {};
  }

  void _ecrireAcquittees(Map<String, String> a) {
    final col = magasin.collection('reglages');
    final f = col.actives.where((x) => x['id'] == _idAcquittees).firstOrNull;
    if (f == null) {
      col.inserer({'id': _idAcquittees, 'statut': 'actif', 'valeur': a});
    } else {
      col.mettreAJour(_idAcquittees, {'valeur': a});
    }
  }

  /// Acquitter une ligne GROUPÉE acquitte ses membres : sinon le badge ne bougerait pas, et l'agent cliquerait sans effet visible.
  void acquitter(AlerteNotif n) {
    final a = acquittees();
    final quand = _horloge().toIso8601String();
    a[n.cle] = quand;
    for (final m in n.membres) {
      a[m] = quand;
    }
    _ecrireAcquittees(a);
  }

  void reprendre(AlerteNotif n) {
    final a = acquittees();
    a.remove(n.cle);
    for (final m in n.membres) {
      a.remove(m);
    }
    _ecrireAcquittees(a);
  }

  bool _pourMoi(_Ligne n, String r, DonneesNavigation nav, DroitsGestes gestes) {
    if (n.postes != null && !n.postes!.contains(r)) return false;
    if (n.geste != null && !gestes.peut(r, n.geste!)) return false;
    if (n.ecranEdite != null && !nav.matrice.peutEditer(r, n.ecranEdite!)) return false;
    if (n.lien != null) {
      final e = nav.manifeste.ecran(n.lien!);
      if (e != null && !ecranOuvertAuRole(nav, r, e.id)) return false;
    }
    return true;
  }

  /// Ce que la cloche et le centre affichent : routé par poste et par droits, regroupé au-delà de trois, le plus grave d'abord.
  List<AlerteNotif> collecter({String? poste, bool detaille = false}) {
    final r = poste ?? role();
    final nav = donnees();
    final auj = _horloge();
    final acq = acquittees();
    // Les gestes réservés EN FORCE (fiches `rbac`, rôle archivé, activité fermée) : relus à chaque collecte, une décision de la clinique vaut au repeint suivant.
    final gestes = DroitsGestes(fiches: magasin.collection('rbac').actives, estArchive: nav.matrice.estArchive, ecranActif: nav.matrice.ecranActif);
    final out = <AlerteNotif>[];
    for (final src in _sources) {
      List<_Ligne> lues;
      try {
        lues = src.lire(magasin, auj);
      } catch (_) {
        lues = const [];
      }
      for (final n in lues) {
        if (!_pourMoi(n, r, nav, gestes)) continue;
        // Le serveur et le poste calculent parfois la MÊME alerte (même clé) : celle du poste l'emporte, l'autre ne double pas la cloche.
        if (out.any((x) => x.cle == n.cle)) continue;
        out.add(AlerteNotif(
            cle: n.cle,
            source: src.code,
            categorie: src.categorie,
            domaine: src.domaine,
            priorite: _prioriteReglee(magasin, src.code, auj) ?? n.priorite,
            titre: n.titre,
            detail: n.detail,
            lien: n.lien,
            postes: n.postes,
            acquitteeLe: acq[n.cle],
            filtreLien: n.filtreLien));
      }
    }
    // Le canal sonore : une notification SYSTÈME, distincte du métier.
    if (audioDisponible != null && audioDisponible!() == false) {
      out.add(AlerteNotif(
          cle: 'sys:audio',
          source: 'audio',
          categorie: 'systeme',
          domaine: 'Périphérique audio',
          priorite: 'information',
          titre: 'Sonorisation indisponible sur ce poste',
          detail: 'Le périphérique audio n’a pas répondu. Les alertes restent visibles : cloche, badge et messages fonctionnent normalement.',
          lien: 'cfg-notifications',
          acquitteeLe: acq['sys:audio']));
    }
    final res = detaille ? out : _regrouper(out, acq);
    // Le plus grave d'abord, puis l'ordre alphabétique des titres ; l'ordre d'arrivée départage les égalités (tri STABLE, comme `Array.sort`).
    final lignes = [for (final (i, x) in res.indexed) (i, x)]..sort((x, y) {
        final c = rangPriorite(x.$2.priorite).compareTo(rangPriorite(y.$2.priorite));
        if (c != 0) return c;
        final t = comparerNaturel(x.$2.titre, y.$2.titre);
        return t != 0 ? t : x.$1.compareTo(y.$1);
      });
    return [for (final l in lignes) l.$2];
  }

  List<AlerteNotif> _regrouper(List<AlerteNotif> liste, Map<String, String> acq) {
    final paquets = <String, List<AlerteNotif>>{};
    for (final x in liste) {
      (paquets['${x.source}|${x.priorite}'] ??= []).add(x);
    }
    final out = <AlerteNotif>[];
    final seuil = seuilRegroupement(magasin, _horloge());
    for (final e in paquets.entries) {
      final g = e.value;
      if (g.length < seuil) {
        out.addAll(g);
        continue;
      }
      final lib = _libellesGroupe[g.first.source] ?? ('${g.first.domaine.toLowerCase()} : alertes', '');
      // Une alerte groupée est acquittée si TOUS ses membres le sont, OU si la ligne elle-même l'a été (geste délibéré sur ce que l'on voit).
      final cleGroupe = 'groupe:${e.key}';
      final toutes = g.every((x) => x.acquittee);
      final quand = acq[cleGroupe] ?? (toutes ? g.first.acquitteeLe : null);
      out.add(AlerteNotif(
          cle: cleGroupe,
          source: g.first.source,
          categorie: g.first.categorie,
          domaine: g.first.domaine,
          priorite: g.first.priorite,
          titre: '${nombre(g.length)} ${lib.$1}',
          detail: lib.$2,
          lien: g.first.lien,
          postes: g.first.postes,
          acquitteeLe: quand,
          groupe: true,
          membres: [for (final x in g) x.cle],
          nombre: g.length));
    }
    return out;
  }

  /// Ce qui pèse sur le badge : les non acquittées.
  List<AlerteNotif> enAttente([String? poste]) => [
        for (final n in collecter(poste: poste))
          if (!n.acquittee) n
      ];

  @override
  void dispose() {
    _ecoute.removeListener(notifyListeners);
    super.dispose();
  }
}
