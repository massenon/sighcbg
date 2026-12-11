// LE SOCLE DU JEU BAGUIDI : les référentiels qui ne dépendent d'aucun module (J7 à J9, décision du 08/11/2026) et ce que la clinique d'origine a laissé
// de GÉNÉRIQUE (rôles, matrice des droits, catalogues d'examens). Aucune activité ici : ni patient, ni facture, ni écriture.
//
// Ce qui est à Baguidi est ÉCRIT (plan comptable, actes de médecine du travail, assureurs, entreprises clientes, secteurs, postes) ; ce qui est générique
// est RECOPIÉ du jeu de référence ; tout le reste démarre vide et appartient à une étape suivante (`module_*.dart`).
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';

import 'contexte.dart';

/// Les collections recopiées du jeu de référence parce qu'elles ne portent aucune donnée d'une clinique : rôles, matrice, manifeste, catalogues cliniques
/// (analyses, imagerie, pathologies), barèmes réglementaires, modèles, formats. Les champs `_cree*` sont retirés à la lecture.
const List<String> collectionsGeneriques = [
  'rolesBase', 'modulesManifeste', 'rbac', 'modulesActifs',
  // `typesPiece` n'est PLUS recopié (Direction, 25/11/2026 : le jeu livré des types de pièces certifiantes est VIDÉ ; classeur de sauvegarde et import « types-piece »).
  'naturesFacture', 'centresCouts',
  'examensLabo', 'unitesLabo', 'variablesLabo', 'plagesReactif',
  'examensImagerie', 'variablesImagerie', 'pathologies',
  'regimesTravail', 'grillePrimes', 'historiquePrimes', 'baremeNS131', 'historiqueBareme',
  'objectifsPilotage', 'obligationsFiscales', 'historiqueObligations',
  // la liasse déposée et le classeur de baseline : documents IMPORTÉS en base (source, date de dépôt, auteur) ; la source vit dans tool/donnees/*_demo.json
  'documentsFiscaux',
  'modelesBadge', 'modelesMessage', 'enquetes', 'identiteLegale', 'tachesPlanifiees',
  // le répertoire des ambulances : neuf fiches fictives, marquées « Numéro fictif de démonstration », qui disent elles-mêmes qu'elles sont à remplacer
  'ambulances',
  // le barème de l'AIB par situation de l'acheteur (modèle de la maquette), versionné par date d'effet ; le socle n'en garde que les taux en vigueur (01/12/2026)
  'situationsAib', 'baremeAib',
  // les PARAMÈTRES de l'AIB (base de la retenue, branchement IFU, taux de repli, longueur de l'IFU) : la graine, une version 1 par rubrique, à valider aux
  // Paramètres ; les validations ajoutent des versions datées, elles n'écrasent rien
  'parametresAib',
  // le référentiel e-MCF de la DGI (types de facture, groupes de taxe et d'AIB, modes de paiement) : une version datée, « source : API e-MCF de la DGI, à valider »
  'referentielsEmcf',
];

/// Les sous-comptes à SIX chiffres que les moteurs de `packages/domaine` et les vecteurs emploient (571000 caisse, 706000 prestations, 411000 clients…)
/// et que le plan SYSCOHADA révisé, qui s'arrête à quatre chiffres, ne porte pas. Relevé figé par lecture du code et des vecteurs (08/11/2026) : on
/// n'ajoute pas un compte dont rien ne se sert, on ne modifie ni les moteurs ni les vecteurs. Chacun est rattaché au compte du plan dont il est le
/// préfixe le plus long (571000 sous 571) et marqué source « SIGH ».
const List<String> sousComptesSigh = [
  '101100', '104100', '130000', '131000', '139000', '162000', '211000', '213000', '229000', '231100',
  '235100', '241000', '244100', '244200', '245000', '245100', '275000', '281000', '31000', '311000',
  '312000', '401000', '401110', '401120', '401130', '408000', '411000', '411110', '411200', '422000',
  '423000', '428101', '428200', '431000', '431300', '441100', '442100', '443000', '447000', '449200',
  '521000', '521100', '521200', '521300', '571000', '571100', '601000', '601100', '602100', '603201', '603202',
  '604100', '604200', '604300', '604410', '604420', '604430', '604600', '604700', '605000', '605100',
  '605200', '605300', '605400', '605600', '605700', '605800', '605900', '605901', '608100', '612000',
  '616000', '618100', '618300', '622000', '622300', '622800', '624100', '624200', '624300', '625000',
  '625100', '625200', '625400', '625500', '627700', '628100', '628810', '631800', '631810', '631820',
  '631830', '632400', '632401', '632410', '632700', '634100', '635101', '637100', '638300', '638400',
  '638900', '641100', '641200', '641300', '645000', '646100', '646200', '646210', '646400', '646800',
  '647200', '648000', '651100', '658200', '658800', '661100', '664120', '671200', '701000', '706000',
  '706100', '706200',
  // Référentiel SYSCOHADA de la Direction (07/12/2026, à valider par le comptable) : les comptes par défaut des paramètres comptables (créances patient / compagnie,
  // litigieuse, chèques et cartes à encaisser, monnaie électronique par opérateur, commission TPE, charges HAO).
  '411120', '416100', '513000', '515000', '552000', '552100', '552200', '552300', '631500', '831000',
  // Validations de l'utilisateur du 10/12/2026 : le compte du fournisseur de la sous-traitance du laboratoire (`laboratoire.sousTraitanceCompteFournisseur`), absent du plan livré.
  // Le compte de charge (605800) y figurait déjà.
  '401100',
  // Décision du 10/12/2026 : les sous-comptes de la maternité (`maternite.comptesProduits`), sous le 7061 « dans la Région ».
  '706110', '706120', '706130',
];

/// Les LIBELLÉS propres de certains sous-comptes SIGH (sinon : le libellé du compte parent suivi de « (sous-compte SIGH) »).
const Map<String, String> libellesSousComptesSigh = {
  '706110': 'Prestations — Maternité : accouchements',
  '706120': 'Prestations — Maternité : CPN, CPoN et planification familiale',
  '706130': 'Prestations — Maternité : hospitalisation et suites de couches',
};

void generer(Contexte ctx) {
  _conserverLesGeneriques(ctx);
  _planComptable(ctx);
  _actesEtTarifs(ctx);
  _assureursEtEntreprises(ctx);
  _organisation(ctx);
  _calendrierFiscal(ctx);
  _caisse(ctx);
  _planTravail(ctx);
  _versements(ctx);
}

// --- Génériques --------------------------------------------------------------------------------------------------------------------------------

void _conserverLesGeneriques(Contexte ctx) {
  for (final n in collectionsGeneriques) {
    ctx.remplacer(n, ctx.reference(n));
  }
  // Une fiche de la matrice peut citer, dans son motif, l'agent pour qui le compte avait été demandé : le nom d'une personne d'une autre clinique ne se livre
  // pas (même pseudonymisé).
  ctx.remplacer('rbac', [
    for (final f in ctx.fiches('rbac'))
      {
        ...f,
        if ('${f['motif'] ?? ''}'.startsWith('Compte demandé par la Direction')) 'motif': 'Compte demandé par la Direction.',
      }
  ]);
  // Les deux barèmes de l'AIB (compléments du 16/11/2026, section 7 « Fiscal ») : chaque situation dit son BARÈME ; les deux catégories de la retenue sur la facture d'un
  // TIERS s'ajoutent, SANS taux : l'administrateur le saisit (01/12/2026). Le jeu de référence des tests garde le barème d'origine seul.
  ctx.remplacer('situationsAib', [
    for (final f in ctx.fiches('situationsAib')) {...f, if (f['bareme'] == null) 'bareme': 'situation_acheteur'},
    {'id': 'SAI04', 'statut': 'actif', 'code': 'tiers_personne_physique', 'libelle': 'Tiers personne physique', 'bareme': 'retenue_tiers', 'declencheur': 'choix', 'ordre': 4, 'description': 'Retenue sur la facture d’un tiers personne physique. Choisie à la main par le comptable, jamais d’office.'},
    {'id': 'SAI05', 'statut': 'actif', 'code': 'tiers_personne_morale', 'libelle': 'Tiers personne morale', 'bareme': 'retenue_tiers', 'declencheur': 'choix', 'ordre': 5, 'description': 'Retenue sur la facture d’un tiers personne morale. Choisie à la main par le comptable, jamais d’office.'},
  ]);
  // LE TAUX SE SAISIT (décision du 01/12/2026) : plus aucun taux semé, pas même le 5 % ; le barème est vide. Les taux généraux (salaires, prestations) se règlent
  // aux paramètres datés et se modifient à l'opération ; pour un assureur, le taux se saisit à chaque facture.
  ctx.remplacer('baremeAib', const []);
  _rouvrirLePharmacien(ctx);
  _rouvrirLeRh(ctx);
  _creerLeResponsableBloc(ctx);
  _reglerLeComptable(ctx);
  _ouvrirLaBanqueDeSangAuLaborantin(ctx);
  ctx.note('socle : ${collectionsGeneriques.length} collections génériques recopiées du jeu de référence');
}

/// LE RÔLE PHARMACIEN, ROUVERT (décision de la Direction du 23/11/2026). La matrice engendrée (`rbac.json`) l'a extrait ARCHIVÉ : on ne la modifie pas, c'est la fiche de rôle
/// (`RBAC03`, datée, motivée) et la fiche de base (`rolesBase`) du jeu qui le rouvrent. Périmètre : pharmacie et stock (M6, tout), lecture seule des dossiers utiles à la dispensation (patients,
/// profil, antécédents et allergies, ordonnances et prescriptions), écran des bons de retour (ouvert par le geste `caisse_valider_bon_retour`, d'origine pharmacien et comptable). Ni la caisse
/// (M8), ni la comptabilité (M12), ni MECeF, ni les droits fiscaux : aucun de ces modules n'est ouvert et aucun geste fiscal ne lui est accordé. Ce sont des CASES de la fiche, pas du code :
/// la clinique les change dans « Rôles et permissions ». Ces deux collections font partie des essentielles : un build SANS jeu les garde.
void _rouvrirLePharmacien(Contexte ctx) {
  const lectureSeule = {'voir': true, 'editer': false, 'annuler': false};
  const ferme = {'voir': false};
  final fiche = <String, Object?>{
    'id': 'RBAC03',
    'role': 'pharmacien',
    'libelleOrigine': 'Pharmacien',
    'statut': 'actif',
    'droits': {
      'M1': lectureSeule,
      'M6': {'voir': true, 'editer': true, 'annuler': true},
      'RAP': lectureSeule,
    },
    'droitsEcrans': {
      'dash-pharmacien': {'voir': true, 'editer': true, 'annuler': false},
      // LA CAISSE DE LA PHARMACIE (Direction, 23/11/2026, nuit) : il encaisse aussi les ventes de la pharmacie. Il ouvre la facturation et les paiements (écrans verrouillés par la session de caisse, BK 4)
      // et tient SA caisse (geste `caisse_session`, ci-dessous). Reste fermé : l'état de caisse général, les recettes, les crédits patients, les paramètres de caisse, les factures à un tiers, le rapprochement Mobile Money.
      'm8-facturation': {'voir': true, 'editer': true, 'annuler': false},
      'm8-paiements': {'voir': true, 'editer': true, 'annuler': false},
      'm1-patients': lectureSeule,
      'm1-patient-profil': lectureSeule,
      'm1-antecedents': lectureSeule,
      'm2-ordonnances': lectureSeule,
      'm2-prescriptions': lectureSeule,
      for (final e in const [
        'm1-externe', 'm1-pieces', 'm1-constantes', 'm1-reference', 'm1-contre-reference', 'm1-documents', 'm1-numerisation',
        'm1-dossier-medical', 'm1-dossier-etendu', 'm1-patient-nouveau', 'm1-certificats-externes',
      ])
        e: ferme,
    },
    // Les gestes réservés de la fiche : tenir sa caisse (ouvrir et clôturer sa session). Jamais valider une clôture, régler la caisse, retransmettre MECeF : ils restent refusés.
    'droitsGestes': {d.gesteCaisseSession: true},
    'definiLe': '2026-11-23',
    'definiPar': 'Direction',
    'motif': 'Rôle rouvert sur décision de la Direction du 23/11/2026 (il avait été rouvert le 06/11/2026 avec tous les modules M1 à M10). Périmètre : pharmacie et stock (M6), lecture seule des '
        'dossiers utiles à la dispensation (patients, antécédents et allergies, ordonnances et prescriptions) et validation des bons de retour. Il encaisse aussi les ventes de la pharmacie, dans sa propre session de caisse (sans session, refus nommé) ; ni la caisse générale, ni la comptabilité, ni les droits fiscaux. '
        'Réouverture d’un rôle archivé : rien n’avait été supprimé. Les cases se règlent dans « Rôles et permissions ».',
  };
  ctx.remplacer('rbac', [for (final f in ctx.fiches('rbac')) f['role'] == 'pharmacien' ? fiche : f]);
  // La fiche de base : actif (plus de drapeau d'archivage), avec le périmètre ci-dessus ; `modulesOrigine` garde ce que la maquette lui donnait.
  ctx.remplacer('rolesBase', [
    for (final f in ctx.fiches('rolesBase'))
      if (f['id'] == 'pharmacien')
        {
          ...f,
          'archive': false,
          // Les écrans que sa fiche ouvre, plus les pages communes à tout rôle actif (accueil, authentification, erreurs, aide, assistant) : sans elles l'assistant et l'aide lui seraient fermés.
          'ecrans': {
            for (final e in (fiche['droitsEcrans'] as Map).entries)
              if ((e.value as Map)['voir'] == true) '${e.key}': [1, (e.value as Map)['editer'] == true ? 1 : 0, (e.value as Map)['annuler'] == true ? 1 : 0],
            for (final e in const ['index', 'auth-forgot', 'auth-reset', 'auth-2fa', 'auth-lock', 'error-404', 'error-403', 'plan-du-site', 'aide-apropos', 'contact-editeur', 'sup-assistant', 'enquete-publique', 'parametres-hub']) e: const [1, 1, 1],
          },
          'modules': {
            for (final e in (f['modules'] as Map).entries)
              e.key: switch ('${e.key}') {
                'M1' || 'RAP' => const [1, 0, 0],
                'M6' => const [1, 1, 1],
                _ => e.value,
              },
          },
        }
      else
        f,
  ]);
}

/// LA BANQUE DE SANG AU LABORANTIN (décision de l'utilisateur du 10/12/2026) : le Laborantin (`laborantin`) VOIT et MODIFIE « Banque de sang » (`m5-banque-sang`) et
/// « Donneurs & transfusions » (`m5-donneurs`), sans archivage. La matrice engendrée (`rbac.json`) n'est pas éditée : la décision est une case de la fiche de rôle de la graine,
/// que la clinique règle ensuite dans « Rôles et permissions ». Les postes déjà installés la recevront par la liste versionnée des migrations de droits (A-FAIRE).
void _ouvrirLaBanqueDeSangAuLaborantin(Contexte ctx) {
  const ecriture = {'voir': true, 'editer': true, 'annuler': false};
  ctx.remplacer('rbac', [
    for (final f in ctx.fiches('rbac'))
      if (f['role'] != 'laborantin')
        f
      else
        {
          ...f,
          'droitsEcrans': {...(f['droitsEcrans'] as Map? ?? const {}), 'm5-banque-sang': ecriture, 'm5-donneurs': ecriture},
          'motif': '${f['motif'] ?? ''} Décision de l’utilisateur du 10/12/2026 : il voit et modifie la banque de sang et les donneurs & transfusions (sans archivage).',
        }
  ]);
}

/// LE RÔLE COMPTABLE (décision de la Direction du 07/12/2026, « Certificats, droits du comptable, visa des chefs de service »). Même mécanique que le pharmacien et le RH : la matrice
/// engendrée (`rbac.json`) n'est pas éditée ; la fiche de rôle (`RBAC22`, datée, motivée) et la fiche de base (`rolesBase`) du jeu portent la décision, puis
/// `tools/baguidi/reporter-role-rouvert.mjs --role=comptable` la reporte dans la matrice.
///  * ACCÈS COMPLET : comptabilité SYSCOHADA (M12), rapprochement des paiements (caisse M8), lettrage et rejets (assurances M9), validation des factures fournisseurs (achats),
///    validation de la paie, approbation des remboursements de caisse ; il ne modifie jamais une écriture validée (garde d'intangibilité, contrepassation seulement) ;
///  * LECTURE SEULE : dossiers financiers des patients, registre et bordereaux MECeF, valorisation des stocks (PAMP) ;
///  * RETIRÉS : les tableaux de bord de la Direction (`dash-da`, `dash-croise`), le coût par agent, la rentabilité des groupes ;
///  * les pertes sur créances : sous le seuil paramétré, il les solde ; au-delà, sans seuil réglé, ou en HAO (831), la Direction valide (moteur du recouvrement, refus nommé).
/// Ce sont des CASES de la fiche, pas du code : la clinique les change dans « Rôles et permissions ».
void _reglerLeComptable(Contexte ctx) {
  const tout = {'voir': true, 'editer': true, 'annuler': true};
  const ecriture = {'voir': true, 'editer': true, 'annuler': false};
  const lectureSeule = {'voir': true, 'editer': false, 'annuler': false};
  const ferme = {'voir': false, 'editer': false, 'annuler': false};
  final avant = ctx.fiches('rbac').where((f) => f['role'] == 'comptable').firstOrNull;
  if (avant == null) return;
  final droits = {...(avant['droits'] as Map? ?? const {})};
  final ecrans = {...(avant['droitsEcrans'] as Map? ?? const {})};
  final fiche = <String, Object?>{
    ...avant,
    'droits': {
      ...droits,
      'M12': {'editer': true, 'annuler': true},
      // Lettrage et rejets : écriture et gestes du recouvrement ; pas d'archivage d'une pièce d'assurance (comme le Responsable Assurance, décision du 11/11/2026).
      'M9': {'editer': true, 'annuler': false},
      // MECeF en LECTURE SEULE (séparation des tâches) : registre, bordereaux et journal se lisent, rien ne se transmet ni ne se règle.
      'MECEF': {'editer': false, 'annuler': false},
      'M6': {'editer': false, 'annuler': false},
      'M1': {'editer': false, 'annuler': false},
    },
    'droitsEcrans': {
      ...ecrans,
      'm8-rapprochement-mm': tout,
      'm8-remboursements-caisse': ecriture,
      'm7-factures-fournisseurs': ecriture,
      'm11-validation': ecriture,
      // L'AIB fait partie de la comptabilité (accès complet) : les validations de l'AIB restent ouvertes au comptable.
      'cfg-validations-aib': tout,
      'mecef-config': lectureSeule,
      'dash-da': ferme,
      'dash-croise': ferme,
      'm10-cout-agent': ferme,
      'm12-rentabilite-groupes': ferme,
    },
    'definiLe': '2026-12-07',
    'definiPar': 'Direction',
    'motif': 'Décision de la Direction du 07/12/2026. Accès complet : comptabilité SYSCOHADA, rapprochement des paiements de la caisse, lettrage et rejets des assurances, validation des '
        'factures fournisseurs, validation de la paie, approbation des remboursements de caisse (jamais la modification d’une écriture validée : contrepassation seulement). Lecture seule : '
        'dossiers financiers des patients, MECeF, valorisation des stocks (PAMP). Retirés : tableaux de bord de la Direction, coût par agent, rentabilité des groupes. Pertes sur créances : '
        'sous le seuil paramétré ; au-delà, ou en HAO, validation de la Direction. Les cases se règlent dans « Rôles et permissions ».',
  };
  ctx.remplacer('rbac', [for (final f in ctx.fiches('rbac')) f['role'] == 'comptable' ? fiche : f]);
  // La fiche de base : les écrans que la SUPERPOSITION ouvre réellement (matrice engendrée + fiches de la référence, celle du comptable remplacée par la décision) — le même calcul que
  // la parité « matrice recalculée = matrice extraite » (`droits_a_chaud_test`) : le report converge en une passe de plus.
  List<Map<String, Object?>> lire(String p) => [for (final f in jsonDecode(File(p).readAsStringSync()) as List) (f as Map).cast<String, Object?>()];
  final baseMatrice = d.MatriceDroits.depuisJson((jsonDecode(File('assets/donnees/rbac.json').readAsStringSync()) as Map).cast<String, Object?>());
  final manifeste = d.Manifeste.depuisJson((jsonDecode(File('assets/donnees/manifeste.json').readAsStringSync()) as Map).cast<String, Object?>());
  final references = lire('assets/donnees/rbac.reference.json');
  final fichesRef = [
    for (final f in references) f['role'] == 'comptable' ? fiche : f,
    if (!references.any((f) => f['role'] == 'comptable')) fiche,
  ];
  final mx = d.superposerDroits(baseMatrice, manifeste, rbac: fichesRef, modulesActifs: lire('assets/donnees/modulesActifs.reference.json'));
  // Les pages communes d'abord, puis ce que la superposition ouvre RÉELLEMENT (qui l'emporte : la fiche d'enquête publique, module M13 en lecture, s'y lit sans s'écrire).
  final ouverts = <String, List<int>>{
    for (final e in const ['index', 'auth-forgot', 'auth-reset', 'auth-2fa', 'auth-lock', 'error-404', 'error-403', 'plan-du-site', 'aide-apropos', 'contact-editeur', 'sup-assistant', 'enquete-publique', 'parametres-hub']) e: const [1, 1, 1],
    for (final e in manifeste.tousLesEcrans)
      if (!e.hub && mx.peutVoir('comptable', e.id))
        e.id: [1, mx.peutEditer('comptable', e.id) ? 1 : 0, mx.peutAnnuler('comptable', e.id) ? 1 : 0],
  };
  ctx.remplacer('rolesBase', [
    for (final f in ctx.fiches('rolesBase'))
      if (f['id'] == 'comptable')
        {
          ...f,
          'ecrans': {for (final id in ouverts.keys.toList()..sort()) id: ouverts[id]},
          'modules': {
            for (final e in (f['modules'] as Map).entries)
              e.key: switch ('${e.key}') {
                'M12' => const [1, 1, 1],
                'M9' => const [1, 1, 0],
                'MECEF' || 'M6' || 'M1' => const [1, 0, 0],
                _ => e.value,
              },
          },
        }
      else
        f,
  ]);
}

/// LE RÔLE RH, ROUVERT (réponses de la Direction du 24/11/2026). Même mécanique que le pharmacien : la matrice engendrée (`rbac.json`) le garde ARCHIVÉ et n'est pas modifiée ; la fiche de
/// rôle (`RBAC05`, datée, motivée) et la fiche de base (`rolesBase`) du jeu le rouvrent.
///
/// PÉRIMÈTRE (précision de la Direction du 24/11/2026, lot 6 : « il faut donner TOUS LES DROITS à RH dans son rôle ») : TOUT le domaine RH, réglable ensuite par la fiche de rôle :
///  * le module Ressources humaines (M10) en entier, en écriture : personnel, contrats, planning, pointage, congés, missions, évaluations, sanctions, primes, frais de participation,
///    fiches de poste, et les écrans ajoutés par le poste (affectations, propositions de rémunération, grille salariale : droits dérivés du « Personnel ») ;
///  * la paie (M11) en entier : calcul, bulletins, avances, heures supplémentaires, cotisations ; la validation de la paie suit les gestes existants. Le DROIT PAIE (voir et écrire
///    `m11-calcul`, relu par la mère à chaque dépôt) en découle ;
///  * le coût global de l'agent et les statistiques RH (ruban Pilotage), le tableau de bord RH, la bibliothèque des rapports (origine de la maquette, plus de fermeture explicite) ;
///  * TOUS les gestes réservés `rh_*` (affecter, clôturer, proposer, valider : jamais l'auteur, consulter la rémunération, la carrière, statistiques, régler la grille, régler le
///    personnel, planning, pointage), y compris les deux ÉTAPES du circuit (surveillant, DAF : demande de la Direction du 24/11/2026 ; la séparation des tâches se règle par la fiche de rôle).
/// RESTENT FERMÉS (hors domaine RH) : les dossiers de soins (M1, fermés explicitement), la caisse, la comptabilité générale, la pharmacie, le laboratoire (fermés par la matrice d'origine).
/// Ce sont des CASES de la fiche, pas du code : la clinique les change dans « Rôles et permissions ».
void _rouvrirLeRh(Contexte ctx) {
  const tout = {'voir': true, 'editer': true, 'annuler': true};
  const ferme = {'voir': false, 'editer': false, 'annuler': false};
  final fiche = <String, Object?>{
    'id': 'RBAC05',
    'role': 'rh',
    'libelleOrigine': 'Responsable RH',
    'statut': 'actif',
    'droits': {
      'M10': tout,
      'M11': tout,
      // Fermé EXPLICITEMENT : la maquette rendait les dossiers de soins (M1) au rôle d'origine ; ils ne sont pas du domaine RH.
      'M1': ferme,
    },
    // Écran par écran (une case de module ouvrirait TOUS les tableaux de bord et rapports, ceux des autres métiers compris) : le coût global de l'agent (rangé au Pilotage, absent du rôle
    // à la maquette) et le tableau de bord RH ; les écrans RH du Pilotage ajoutés par le poste suivent leur geste (`rh_statistiques`).
    'droitsEcrans': {
      'dash-rh': tout,
      'm10-cout-agent': tout,
    },
    'droitsGestes': <String, bool>{
      for (final g in d.gestesReserves)
        if (g.id.startsWith('rh_')) g.id: true,
    },
    'definiLe': '2026-11-24',
    'definiPar': 'Direction',
    'motif': 'Rôle rouvert sur décision de la Direction du 24/11/2026 (il avait été rouvert le 06/11/2026 avec tous les modules, puis son périmètre est resté porté par la DAF). Précision de la '
        'Direction du 24/11/2026 : « il faut donner tous les droits à RH dans son rôle ». Périmètre : tout le domaine RH, ressources humaines (M10) et paie (M11) en écriture, avec le droit paie, '
        'coût de l’agent, statistiques RH, tableau de bord RH, et tous les gestes du module RH (affecter, clôturer, proposer, valider une rémunération sans jamais valider la sienne, consulter '
        'la rémunération et la carrière, régler la grille). Restent fermés : les dossiers de soins, la caisse, la comptabilité générale, la pharmacie et le laboratoire. Réouverture d’un rôle '
        'archivé : rien n’avait été supprimé. Les cases se règlent dans « Rôles et permissions ».',
  };
  ctx.remplacer('rbac', [for (final f in ctx.fiches('rbac')) f['role'] == 'rh' ? fiche : f]);
  // La fiche de base : ses `ecrans` sont ceux que la matrice EN FORCE lui ouvre réellement (même moteur que le poste, écrans ajoutés compris), pas une liste recopiée à la main.
  final matrice = DonneesNavigation.depuisDossier().aChaud(Magasin({'rbac': ctx.fiches('rbac'), 'modulesActifs': ctx.fiches('modulesActifs')}));
  final ecrans = <String, List<int>>{
    for (final e in matrice.manifeste.tousLesEcrans)
      if (matrice.matrice.peutVoir('rh', e.id))
        e.id: [1, matrice.matrice.peutEditer('rh', e.id) ? 1 : 0, matrice.matrice.peutAnnuler('rh', e.id) ? 1 : 0],
    for (final e in const ['index', 'auth-forgot', 'auth-reset', 'auth-2fa', 'auth-lock', 'error-404', 'error-403', 'plan-du-site', 'aide-apropos', 'contact-editeur', 'sup-assistant', 'enquete-publique', 'parametres-hub']) e: const [1, 1, 1],
  };
  ctx.remplacer('rolesBase', [
    for (final f in ctx.fiches('rolesBase'))
      if (f['id'] == 'rh')
        {
          ...f,
          'archive': false,
          'ecrans': {for (final id in ecrans.keys.toList()..sort()) id: ecrans[id]},
          'modules': {
            for (final e in (f['modules'] as Map).entries)
              e.key: switch ('${e.key}') {
                'M10' || 'M11' || 'RAP' || 'DASH' => const [1, 1, 1],
                'M1' => const [0, 0, 0],
                _ => e.value,
              },
          },
        }
      else
        f,
  ]);
}

/// LE RÔLE « RESPONSABLE BLOC OPÉRATOIRE » (`responsable_bloc`), CRÉÉ sur décision de la Direction du 25/11/2026, sur le modèle du Responsable Radiologie et du
/// Responsable Assurance : une fiche de rôle CRÉÉE (`nouveau`, `RBAC28`, datée, motivée) et sa fiche de base (`rolesBase`). Aucune personne fictive, aucun compte
/// créé d'office : l'administrateur y affecte la personne nommée.
///
/// PÉRIMÈTRE (ce sont des CASES de la fiche, réglables dans « Rôles et permissions ») :
///  * les écrans du bloc (module M3) : la consultation pré-anesthésique et les deux écrans que le poste range autour d'elle et dont ils reçoivent les droits (« Programmation du bloc »,
///    avec ses textes de consentement, et « Dossier opératoire »), les check-listes du bloc, en écriture ; les comptes rendus opératoires et d'anesthésie, les statistiques du bloc, en lecture ;
///  * les dossiers des patients en LECTURE (répertoire, profil, antécédents et allergies, dossier médical), le planning des gardes en lecture, la liste des validations en lecture ;
///  * l'accueil : son tableau de bord (`dash-responsable-bloc`, écran AJOUTÉ par le poste, demande de la Direction du 25/11/2026), qui reçoit les droits du tableau du chirurgien ;
///  * les gestes viennent de leur ORIGINE (`gestes_reserves.dart`) : valider les check-listes du bloc, programmer et annuler une intervention, faire signer le
///    consentement, valider un texte de consentement.
/// Tout le reste est FERMÉ : aucun module n'est ouvert en entier (caisse, comptabilité, paie, RH, stock, laboratoire, paramétrage et administration du système restent fermés).
void _creerLeResponsableBloc(Contexte ctx) {
  const ferme = {'voir': false, 'editer': false, 'annuler': false};
  const lecture = {'voir': true, 'editer': false, 'annuler': false};
  const ecriture = {'voir': true, 'editer': true, 'annuler': false};
  const role = 'responsable_bloc';
  final fiche = <String, Object?>{
    'id': 'RBAC28',
    'role': role,
    'statut': 'actif',
    'nouveau': true,
    'libelle': 'Responsable Bloc Opératoire',
    'libelleCourt': 'Resp. Bloc',
    'couleur': 'success',
    'accueil': 'dash-responsable-bloc',
    'droits': {
      for (final m in const ['M1', 'M2', 'M3', 'M4', 'M5', 'M6', 'M7', 'M8', 'M9', 'MECEF', 'M10', 'M11', 'M12', 'M13', 'GED', 'RAP', 'M14', 'CFG']) m: ferme,
    },
    'droitsEcrans': {
      // Le tableau du chirurgien est le MODÈLE des droits de son accueil (`dash-responsable-bloc`, droits dérivés) : il le lit aussi.
      'dash-chirurgien': ecriture,
      'm3-cpa': ecriture,
      'm3-bloc-checklist': ecriture,
      'm3-bloc-cro': lecture,
      'm3-cr-anesthesie': lecture,
      'm3-stats-bloc': lecture,
      'm1-patients': lecture,
      'm1-patient-profil': lecture,
      'm1-antecedents': lecture,
      'm1-dossier-medical': lecture,
      'm10-planning': lecture,
      'adm-validations': lecture,
    },
    'definiLe': '2026-11-25',
    'definiPar': 'Direction',
    'motif': 'Responsable Bloc Opératoire, rôle créé sur décision de la Direction du 25/11/2026 (sur le modèle du Responsable Radiologie et du Responsable Assurance). Il tient le bloc : '
        'programmation des interventions et textes de consentement, dossier opératoire, check-listes d’entrée et de sortie (il les valide), consultation pré-anesthésique ; il relit les comptes '
        'rendus opératoires et d’anesthésie, les dossiers des patients et le planning des gardes sans les modifier. Aucun accès financier, RH, de paramétrage ni d’administration du système. '
        'Aucune personne n’y est affectée d’office : l’administrateur y affecte la personne nommée.',
  };
  // Idempotent : la référence des tests (`test/fixtures/jeu_reference`) porte déjà cette fiche, recopiée du jeu livré ; elle est remplacée, jamais doublée.
  ctx.remplacer('rbac', [for (final f in ctx.fiches('rbac')) if (f['role'] != role) f, fiche]);
  // La fiche de base : ses `ecrans` sont ceux que la matrice EN FORCE lui ouvre réellement (même moteur que le poste, écrans ajoutés compris), plus les pages communes à tout rôle actif.
  final matrice = DonneesNavigation.depuisDossier().aChaud(Magasin({'rbac': ctx.fiches('rbac'), 'modulesActifs': ctx.fiches('modulesActifs')}));
  final ecrans = <String, List<int>>{
    for (final e in matrice.manifeste.tousLesEcrans)
      if (matrice.matrice.peutVoir(role, e.id))
        e.id: [1, matrice.matrice.peutEditer(role, e.id) ? 1 : 0, matrice.matrice.peutAnnuler(role, e.id) ? 1 : 0],
    for (final e in const ['index', 'auth-forgot', 'auth-reset', 'auth-2fa', 'auth-lock', 'error-404', 'error-403', 'plan-du-site', 'aide-apropos', 'contact-editeur', 'sup-assistant', 'enquete-publique', 'parametres-hub']) e: const [1, 1, 1],
  };
  // Les modules : ceux d'un rôle créé de la même façon (le Responsable Radiologie), tous fermés sauf le pilotage et les tableaux de bord (ouverts à l'origine à tout rôle créé).
  final modele = ctx.fiches('rolesBase').firstWhere((f) => f['id'] == 'responsable_radiologie');
  ctx.remplacer('rolesBase', [
    for (final f in ctx.fiches('rolesBase')) if (f['id'] != role) f,
    {
      'id': role,
      'label': fiche['libelle'],
      'short': fiche['libelleCourt'],
      'color': fiche['couleur'],
      'home': fiche['accueil'],
      'labelOrigine': fiche['libelle'],
      'shortOrigine': fiche['libelleCourt'],
      'archive': false,
      'modules': {
        for (final e in (modele['modules'] as Map).entries)
          '${e.key}': switch ('${e.key}') {
            'PIL' || 'DASH' || 'AUTH' || 'SUP' => e.value,
            _ => const [0, 0, 0],
          },
      },
      'ecrans': {for (final id in ecrans.keys.toList()..sort()) id: ecrans[id]},
    },
  ]);
}

// --- Plan comptable (J9) -----------------------------------------------------------------------------------------------------------------------

String _journalDe(String num) {
  if (RegExp(r'^40').hasMatch(num)) return 'ACH';
  if (RegExp(r'^41').hasMatch(num)) return 'VTE';
  if (RegExp(r'^4[23]').hasMatch(num) || RegExp(r'^66').hasMatch(num)) return 'SAL';
  if (RegExp(r'^631').hasMatch(num) || RegExp(r'^52').hasMatch(num)) return 'BQ';
  if (RegExp(r'^57').hasMatch(num)) return 'CAI';
  if (num.startsWith('2')) return 'IMM';
  if (num.startsWith('6')) return 'ACH';
  if (num.startsWith('7')) return 'VTE';
  return 'OD';
}

void _planComptable(Contexte ctx) {
  final lignes = File('tool/donnees/plan-comptable-syscohada-revise.csv').readAsStringSync().split('\n').skip(1);
  final plan = <String, String>{};
  for (final l in lignes) {
    final t = l.trimRight();
    if (t.isEmpty) continue;
    final i = t.indexOf(';');
    plan[t.substring(0, i).trim()] = t.substring(i + 1).trim();
  }
  if (plan.length != 1332) throw StateError('Le plan SYSCOHADA révisé doit compter 1 332 comptes, il en compte ${plan.length}.');
  final ajouts = <String, ({String libelle, String parent})>{};
  for (final num in sousComptesSigh) {
    if (plan.containsKey(num)) continue;
    String? parent;
    for (var n = num.length - 1; n >= 1; n--) {
      if (plan.containsKey(num.substring(0, n))) {
        parent = num.substring(0, n);
        break;
      }
    }
    if (parent == null) throw StateError('Le sous-compte $num n\'a aucun compte parent dans le plan.');
    ajouts[num] = (libelle: libellesSousComptesSigh[num] ?? '${plan[parent]} (sous-compte SIGH)', parent: parent);
  }
  final tous = <String, Fiche>{
    for (final e in plan.entries)
      e.key: {
        'statut': 'actif',
        'num': e.key,
        'libelle': e.value,
        'classe': int.parse(e.key[0]),
        'journal': _journalDe(e.key),
        'source': 'SYSCOHADA révisé',
      },
    for (final e in ajouts.entries)
      e.key: {
        'statut': 'actif',
        'num': e.key,
        'libelle': e.value.libelle,
        'classe': int.parse(e.key[0]),
        'journal': _journalDe(e.key),
        'source': 'SIGH',
        'parent': e.value.parent,
        'imputable': true,
      },
  };
  final nums = tous.keys.toList()..sort();
  var i = 0;
  ctx.remplacer('comptes', [
    for (final n in nums) {'id': 'CPT${(++i).toString().padLeft(4, '0')}', ...tous[n]!}
  ]);
  ctx.note('socle : plan comptable ${plan.length} comptes SYSCOHADA révisé + ${ajouts.length} sous-comptes SIGH');
}

// --- Actes et tarifs (J7) ----------------------------------------------------------------------------------------------------------------------

/// AUCUN PRIX NE SORT DU GÉNÉRATEUR (décision de la Direction, 21/11/2026) : le poste démarre sans prix, la clinique saisit sa grille. Les prix de la référence ne servent QU'À
/// FABRIQUER les montants des pièces de démonstration (factures, prescriptions, consultations : une pièce émise garde son montant) ; la dernière étape (`sans_prix.dart`)
/// les retire de toutes les fiches de référentiel (actes, analyses, catalogue tarifaire, types de chambre) et le jeu ne porte aucune version de prix.
void _actesEtTarifs(Contexte ctx) {
  final actes = ctx.reference('actes');
  final tarifs = ctx.reference('catalogueTarifs');
  // Actes de médecine du travail : le référentiel porte les cinq prestations SANS prix ; ces montants (10 000, 8 000, 8 000, 5 000, 5 000 non assuré) ne servent qu'aux pièces de démonstration. L'assuré paie 60 %
  // (la règle de la grille, vérifiée sur la consultation : 5 000 non assuré, 3 000 assuré). Les deux pièces d'aptitude sont des certificats : comme tous les
  // certificats de la grille, elles ne sont couvertes que par SOS et leur tarif est le même assuré ou non.
  const mt = [
    ('MT01', 'MT-EMB', 'Visite médicale d’embauche', 10000, 'CONSULTATION', true),
    ('MT02', 'MT-PER', 'Visite médicale périodique', 8000, 'CONSULTATION', true),
    ('MT03', 'MT-REP', 'Visite médicale de reprise', 8000, 'CONSULTATION', true),
    ('MT04', 'MT-FAP', 'Fiche d’aptitude', 5000, 'CERTIFICAT', false),
    ('MT05', 'CERT-APT', 'Certificat d’aptitude', 5000, 'CERTIFICAT', false),
  ];
  var n = tarifs.length;
  for (final (code, codeTarif, libelle, prix, famille, assurable) in mt) {
    final assure = assurable ? (prix * 6 ~/ 10) : prix;
    actes.add({
      'id': 'ACT-$code',
      'code': code,
      'libelle': libelle,
      'secteur': 'Médecine du travail',
      'prix': prix,
      'prixNonAssure': prix,
      'prixAssure': assure,
      'nonCouvert': false,
      'assurable': assurable ? true : 'sos',
      'codeTarif': codeTarif,
      'rapprochement': 'acte propre à Baguidi',
      'statut': 'actif',
    });
    tarifs.add({
      'id': 'TAR${(++n).toString().padLeft(3, '0')}',
      'code': codeTarif,
      'libelle': libelle,
      'famille': famille,
      'prixNonAssure': prix,
      'prixAssure': assure,
      'nonCouvert': false,
      'assurable': assurable ? true : 'sos',
      'statut': 'actif',
    });
  }
  ctx.remplacer('actes', actes);
  ctx.remplacer('catalogueTarifs', tarifs);

  // Catalogue des analyses (collection ET référentiel statique : les deux listes doivent rester identiques) et tarifs journaliers des chambres.
  final analyses = ctx.reference('analyses');
  ctx.remplacer('analyses', analyses);
  ctx.referentiels['analyses'] = analyses;
  // LE RÉFÉRENTIEL DE PRIX UNIQUE (lot TAR) : les prestations (code, libellé, famille, secteur, grille, couverture) viennent de la migration ; ses versions, éphémères, ne servent qu'à fabriquer les pièces.
  final migration = d.tarMigrer(actes: actes, grille: tarifs, analyses: analyses, proposerGrilleAnalyses: false);
  ctx.remplacer('tarifs', migration.tarifs);
  // Les versions servent aux pièces de démonstration (les moteurs de facturation lisent le prix en vigueur) ; la dernière étape (`sans_prix.dart`) les retire du jeu.
  ctx.remplacer('versionsTarif', migration.versions);
  ctx.note('socle : ${actes.length} actes (dont 5 de médecine du travail), ${tarifs.length} lignes de catalogue, ${analyses.length} analyses (prix retirés à la dernière étape)');
}

// --- Assureurs et entreprises clientes (J6, J8) ------------------------------------------------------------------------------------------------

/// Les trois compagnies avec lesquelles la démonstration porte une convention FICTIVE.
const List<String> compagniesConventionnees = ['NSIA', 'SUNU', 'SANLAM'];

void _assureursEtEntreprises(Contexte ctx) {
  final assureurs = <Fiche>[];
  for (final a in ctx.reference('assureurs')) {
    final signee = compagniesConventionnees.contains(a['code']);
    assureurs.add({
      ...a,
      'convention': signee ? 'Signée' : 'Aucune',
      'assures': 0,
      if (signee) ...{
        'conventionFictive': true,
        'dateConvention': '2026-08-01',
        'noteConvention': 'Convention fictive de démonstration : à remplacer par la convention réellement signée.',
      }
    });
  }
  ctx.remplacer('assureurs', assureurs);
  ctx.remplacer('garanties', const []);
  // LE BARÈME DE RÉFÉRENCE du régime employeur (document du 18/06/2026) est un RÉFÉRENTIEL du jeu, daté (`referentiels.garanties`) : il n'est plus une constante du code. Il donne la STRUCTURE
  // d'une convention (vingt garanties, exclusions, accords préalables) ; la collection `garanties` reste vide à l'amorçage, aucune convention n'étant signée.
  ctx.referentiels['garanties'] = jsonDecode(File('tool/donnees/bareme_garanties_20260618.json').readAsStringSync());
  ctx.referentiels.remove('secteursActivite');

  // Les six entreprises clientes de la médecine du travail : souscripteurs (employeurs), FICTIVES. Aucun numéro de téléphone n'est inventé.
  const entreprises = [
    ('Société Cotonnière du Borgou', 'NSIA', 60, 25),
    ('Huilerie de Parakou', 'NSIA', 45, 28),
    ('Transports Okpara', 'SUNU', 38, 30),
    ('Brasserie des Collines', 'SUNU', 30, 26),
    ('BTP Alafia', 'SANLAM', 25, 29),
    ('Imprimerie Gurma', 'SANLAM', 20, 27),
  ];
  final noms = {for (final a in assureurs) '${a['code']}': '${a['nom']}'};
  var i = 0;
  ctx.remplacer('souscripteurs', [
    for (final (nom, code, effectif, jour) in entreprises)
      {
        'id': 'SOU${(++i).toString().padLeft(3, '0')}',
        'statut': 'actif',
        'nom': nom,
        'categorie': 'entreprise',
        'assureur': code,
        'assureurNom': noms[code],
        'police': '$code/2026/${(200 + i).toString().padLeft(4, '0')}',
        'effectif': effectif,
        'contact': 'Contact fictif : responsable du personnel',
        'dateDebut': '2026-08-01',
        'periodiciteFacturation': 'mensuelle',
        'jourFacturation': jour,
        'conventionVisites': true,
        'grilleSaisie': false,
        'actesExclus': const <String>[],
        'produitsExclus': const <String>[],
        'accordPrealable': const <String>[],
        'fictif': true,
        'source': 'Entreprise fictive de démonstration (convention de visites de médecine du travail)',
      }
  ]);
  ctx.note('socle : 13 assureurs conservés (3 conventions fictives : ${compagniesConventionnees.join(', ')}), 6 entreprises fictives souscriptrices');
}

// --- Secteurs, postes, organigramme (J3, décision du 08/11/2026) ------------------------------------------------------------------------------

/// Un poste de l'organigramme réel avec sa place dans le graphe imprimé. `parent` est le RANG (1 = premier poste) du rattachement, 0 pour le sommet.
class _PosteOrg {
  const _PosteOrg(this.code, this.codeLegende, this.libelle, this.role, this.parent, this.niveau, this.cx, this.cy, this.l, this.h,
      {this.titulaire = '', this.lien, this.barre, this.coude, this.effectif = 1});
  final String code, libelle, role, titulaire;
  final String? codeLegende, lien;
  final int parent, niveau, cx, cy, l, h;
  final int? barre;
  final (int, int)? coude;
  final int effectif;
}

/// Les six secteurs que portent les neuf personnes (libellés en casse normale, comme les services saisis au personnel : une seule écriture par service, 24/11/2026). Rien n'est repris de l'organigramme de la clinique d'origine. Le responsable n'est nommé que lorsqu'il
/// est la seule personne du secteur : désigner l'un des deux comptables ou l'un des deux responsables RH serait inventer une hiérarchie.
void _organisation(Contexte ctx) {
  const source = 'Organisation de la Clinique Baguidi limitée aux neuf personnes de la démonstration : à compléter par la Direction';
  const secteurs = [
    ('DIR', 'Direction', 'BAGUIDI Rafiou', 'Directeur Général', 'direction'),
    ('CPT', 'Comptabilité', '', 'Comptable', 'comptable'),
    ('RHU', 'Ressources humaines', '', 'Responsable des ressources humaines', 'rh'),
    ('MGE', 'Médecine générale', 'IDOHOU Abraham', 'Médecin', 'medecin'),
    ('SOI', 'Soins infirmiers', 'AKONDE Octave', 'Infirmier', 'infirmier'),
    ('ADM', 'Administration', '', 'Direction', 'direction'),
    // Les services de l'organigramme que les neuf personnes ne couvrent pas (Direction, 25/11/2026 : « RH, assurance, radiologie manquent ») : sans responsable nommé, à désigner par la Direction.
    ('RAD', 'Radiologie', '', 'Responsable radiologie', 'responsable_radiologie'),
    ('ASS', 'Assurance', '', 'Responsable assurance', 'responsable_assurance'),
    ('LAB', 'Laboratoire', '', 'Responsable laboratoire', 'laborantin'),
    ('MAT', 'Maternité', '', 'Responsable maternité', 'sage_femme'),
    ('ECH', 'Échographie', '', 'Responsable échographie', 'echographiste'),
    ('BLO', 'Bloc opératoire', '', 'Responsable bloc opératoire', 'responsable_bloc'),
    ('CAI', 'Facturation et caisse', '', 'Facturation caisse', 'caissier'),
    ('INF', 'Informatique', '', 'Responsable informatique', 'admin'),
  ];
  var i = 0;
  ctx.remplacer('secteurs', [
    for (final (code, libelle, responsable, qualification, role) in secteurs)
      {
        'id': 'SEC${(++i).toString().padLeft(2, '0')}',
        'statut': 'actif',
        'ordre': i,
        'code': code,
        'libelle': libelle,
        'responsable': responsable,
        'qualification': qualification,
        'role': role,
        'source': source,
      }
  ]);
  // L'ORGANISATION RÉELLE de la clinique (fiche FCH_GRH_006 du 03/05/2023, remise par la Direction) : dix-neuf postes, six niveaux. Chaque poste porte de quoi
  // redessiner le graphe imprimé à l'identique (niveau, centre, taille, type de lien, barre, coude) ; le moteur ne connaît aucune coordonnée. Les titulaires
  // ne figurent pas au document : seul le Directeur Général est connu du jeu, les autres postes restent à compléter par la Direction. Unité de grille : celle
  // de la première page du document (1520 de large), origine sous le cartouche.
  const sourcePoste = 'Organigramme de la Clinique Baguidi, fiche FCH_GRH_006 du 03/05/2023 (document remis par la Direction)';
  const postes = <_PosteOrg>[
    _PosteOrg('DG/ MC', 'DG/MC', 'Directeur Général/ Médecin chef', 'direction', 0, 1, 800, 42, 206, 43, titulaire: 'BAGUIDI Rafiou'),
    _PosteOrg('SM', 'SM', 'Secrétaire médicale', 'agentadmin', 1, 1, 1030, 97, 122, 34, lien: 'accole'),
    _PosteOrg('MG', 'MG', 'Médecin Généraliste', 'medecin', 1, 2, 666, 210, 166, 43, barre: 137),
    _PosteOrg('MP', 'MP', 'Médecin pédiatre', 'medecin', 1, 2, 1396, 216, 142, 39, barre: 137),
    _PosteOrg('CARH', 'CARH', 'Chargé de l’Administration et des Ressource Humaines', 'rh', 1, 3, 424, 336, 142, 45, barre: 258),
    _PosteOrg('', null, 'Responsable Comptable', 'comptable', 1, 3, 660, 330, 178, 80, barre: 258),
    _PosteOrg('RE', 'RE', 'Responsable Echographie', 'echographiste', 1, 3, 862, 337, 105, 48, barre: 258),
    _PosteOrg('RM', 'RM', 'Responsable Maternité', 'sage_femme', 1, 3, 1010, 339, 106, 45, barre: 258),
    _PosteOrg('RR', 'RR', 'Responsable Radiologie', 'responsable_radiologie', 1, 3, 1170, 337, 90, 48, barre: 258),
    _PosteOrg('RL', 'RL', 'Responsable Laboratoire', 'laborantin', 1, 3, 1395, 333, 105, 56, barre: 258),
    _PosteOrg('FC', 'FC', 'Facturation Caisse', 'caissier', 1, 4, 52, 560, 64, 49, barre: 258),
    _PosteOrg('RA', 'RA', 'Responsable Assurance', 'responsable_assurance', 1, 4, 224, 558, 68, 52, barre: 258),
    _PosteOrg('AR', 'AR', 'Agent de Recouvrement', 'aide_comptable', 1, 5, 283, 681, 105, 52, barre: 258),
    _PosteOrg('RSI', 'RSI', 'Responsable Soin Infirmier', 'surveillant', 10, 4, 1381, 559, 102, 54, lien: 'direct'),
    _PosteOrg('AS', 'AS', 'Agent de Sécurité', 'agentadmin', 14, 5, 1383, 675, 99, 51, lien: 'direct'),
    _PosteOrg('ADS', 'ADS', 'Agent De Sécurité', 'agentadmin', 5, 6, 286, 792, 99, 36, barre: 722, coude: (487, 453)),
    _PosteOrg('AE', 'AES', 'Agent d’Entretien et de Service', 'agentadmin', 5, 6, 727, 785, 60, 36, barre: 722, coude: (487, 453)),
    _PosteOrg('CVA/ AIM', 'CVA/ AIM', 'Conducteur de Véhicule Administratif/ Agent d’Infrastructure et Maintenance', 'ambulancier', 5, 6, 488, 792, 134, 36, barre: 722, coude: (487, 453)),
    _PosteOrg('RI', 'RI', 'Responsable informatique', 'admin', 5, 6, 885, 785, 60, 36, barre: 722, coude: (487, 453)),
    // POSTE FICTIF de démonstration (24/11/2026) : le second agent de la Direction n'a pas de poste à la fiche FCH_GRH_006. Sans code ni légende, accolé au Directeur Général ; marqué fictif.
    _PosteOrg('', null, 'Assistant de Direction', 'direction', 1, 1, 570, 97, 122, 34, lien: 'accole'),
    // POSTE CRÉÉ par décision de la Direction du 25/11/2026 (rôle « Responsable Bloc Opératoire ») : absent de la fiche FCH_GRH_006, rattaché à la Direction médicale comme RR et RA.
    // EFFECTIF 0 : aucune personne n'y est affectée d'office (l'administrateur y affecte la personne nommée). Niveau 4, dans un espace libre du graphe (aucun trait ne croise un cadre).
    _PosteOrg('RBO', 'RBO', 'Responsable Bloc Opératoire', 'responsable_bloc', 1, 4, 1265, 558, 96, 52, barre: 258, effectif: 0),
  ];
  // La légende suit l'ordre du document (RSI avant RA, AES avant CVA/ AIM) : ce n'est pas l'ordre du graphe. RBO, créé après le document (25/11/2026), ferme la légende.
  const ordreLegende = ['DG/ MC', 'SM', 'MG', 'MP', 'CARH', 'RE', 'RM', 'RR', 'RL', 'RSI', 'RA', 'AR', 'FC', 'ADS', 'AE', 'CVA/ AIM', 'AS', 'RI', 'RBO'];
  String idPoste(int n) => 'PST${n.toString().padLeft(3, '0')}';
  var p = 0;
  ctx.remplacer('postes', [
    for (final x in postes)
      {
        'id': idPoste(++p),
        'statut': 'actif',
        if (x.parent > 0) 'parentId': idPoste(x.parent),
        'poste': x.libelle,
        if (x.code.isNotEmpty) 'code': x.code,
        if (x.codeLegende != null && x.codeLegende != x.code) 'codeLegende': x.codeLegende,
        if (x.code.isNotEmpty) 'ordreLegende': ordreLegende.indexOf(x.code) + 1,
        'effectif': x.effectif,
        'titulaire': x.titulaire,
        'chef': false,
        'role': x.role,
        'niveau': x.niveau,
        'x': x.cx,
        'y': x.cy,
        'largeur': x.l,
        'hauteur': x.h,
        if (x.lien != null) 'lien': x.lien,
        if (x.barre != null) 'barre': x.barre,
        if (x.coude != null) ...{'coudeX': x.coude!.$1, 'coudeY': x.coude!.$2},
        'source': x.libelle == 'Assistant de Direction'
            ? 'Poste fictif de démonstration (24/11/2026), à confirmer par la Direction : absent de la fiche FCH_GRH_006'
            : x.code == 'RBO'
                ? 'Poste créé par décision de la Direction du 25/11/2026 (rôle Responsable Bloc Opératoire), absent de la fiche FCH_GRH_006 : place dans le graphe à confirmer'
                : sourcePoste,
        if (x.libelle == 'Assistant de Direction') 'fictif': true,
      }
  ]);
  // Les mentions de la fiche (référence, date, version, titres, mention de propriété) et la grille du graphe : la GRAINE du domaine, amorcée en base. C'est la
  // fiche de la collection qui est en force, modifiable à « Organisation & organigramme ».
  ctx.remplacer('fichesDocumentaires', [d.ParametresFiche.graine.versFiche()]);
  ctx.note('socle : 14 secteurs (les six des neuf personnes et ceux de la fiche d’organisation) ; ${postes.length} postes de l\'organigramme réel (FCH_GRH_006) et sa fiche documentaire');
}

// --- Calendrier fiscal (décisions du 06/11/2026 et du 09/11/2026) -----------------------------------------------------------------------------

/// La CNSS se SÉPARE en deux obligations (Direction, 09/11/2026), toutes deux lues dans le calendrier du domaine — le jour n'est écrit nulle part ici :
///  - `CNSS` (identifiant technique historique) devient la « Déclaration unique (ITS, VPS, déclaration CNSS) », au jour de la donnée (le 10) ;
///  - `CNSS-VERS`, nouvelle, est le versement des cotisations (le 15), MARQUÉE NON ARRÊTÉE : la Direction l'arrêtera après confirmation auprès de la CNSS.
/// Les autres échéances héritées sont GARDÉES : le régime d'imposition de Baguidi est à revoir par le comptable, et chaque fiche le dit.
void _calendrierFiscal(Contexte ctx) {
  final declaration = d.cfbCalendrierFiscal.firstWhere((o) => o.code == 'CNSS');
  final versement = d.cfbCalendrierFiscal.firstWhere((o) => o.code == 'CNSS-VERS');
  final fiches = <Fiche>[];
  for (final o in ctx.fiches('obligationsFiscales')) {
    if (o['type'] != 'obligation') {
      fiches.add(o);
      continue;
    }
    if (o['code'] == 'CNSS') {
      fiches.add({
        ...o,
        'libelle': declaration.libelle,
        'jour': declaration.jour,
        'part': declaration.part,
        'declaration': declaration.declaration,
        'note': declaration.note,
        'source': declaration.source,
      });
    } else {
      fiches.add({
        ...o,
        // « Fin du mois » s'écrit 31 (le moteur tombe au dernier jour RÉEL du mois) : la donnée héritée portait 28, contournement du plafond de l'ancien moteur.
        if (o['code'] == 'CCIB-DECL') 'jour': d.cfbCalendrierFiscal.firstWhere((x) => x.code == 'CCIB-DECL').jour,
        'aRevoir': true,
        'noteRegime': 'Échéance héritée du calendrier d’origine : le régime d’imposition de la Clinique Baguidi est à revoir par le comptable (décision du 06/11/2026).',
        'source': 'Calendrier hérité du logiciel d’origine ; régime d’imposition à revoir par le comptable de la clinique',
      });
    }
  }
  // Le versement est inséré APRÈS la dernière obligation (avant la fiche des paramètres ORTB) : aucun identifiant FIS existant ne bouge.
  final rang = fiches.lastIndexWhere((f) => f['type'] == 'obligation') + 1;
  final n = fiches.where((f) => f['type'] == 'obligation').length + 1;
  fiches.insert(rang, d.cfbFicheDepuisObligation(versement, id: 'FIS${n.toString().padLeft(2, '0')}'));
  ctx.remplacer('obligationsFiscales', fiches);
  ctx.note('socle : CNSS scindée (déclaration unique au ${declaration.jour}, versement au ${versement.jour} non arrêté), ${fiches.where((f) => f['aRevoir'] == true).length} autres échéances gardées et marquées à revoir');
}

// --- Caisse ------------------------------------------------------------------------------------------------------------------------------------

/// Le seul compte de trésorerie qu'une démonstration sans banque connaît : la caisse (571000). Les comptes bancaires de la clinique d'origine portaient
/// des numéros de compte réels : ils ne sont pas repris.
void _caisse(Contexte ctx) {
  ctx.remplacer('banques', [
    for (final b in ctx.reference('banques'))
      if (b['nature'] == 'caisse') b
  ]);
}

// --- Versements (Direction de Baguidi, 20/11/2026, §13) ----------------------------------------------------------------------------------------------

/// Les TYPES et les MODALITÉS de versement sont SEMÉS depuis le domaine : valeurs d'ATTENTE (les modes de `libelles.m8.modesPaiement` que le patient règle, plus « Mobile Money » et ses
/// opérateurs MTN, Moov, Celtiis), toutes marquées « à confirmer par la Direction » (aucun document ne fixe la liste, ni les comptes de trésorerie réels). Le journal des versements
/// reste VIDE : les factures du jeu gardent leur mode unique et se lisent par un versement implicite — aucune pièce n'est réécrite.
void _versements(Contexte ctx) {
  ctx.remplacer(d.colTypesVersement, d.typesVersementSemence());
  ctx.remplacer(d.colModalitesVersement, d.modalitesVersementSemence());
  ctx.remplacer(d.colVersements, const <Fiche>[]);
}

// --- Plan de travail annuel (lot PTA, Direction de Baguidi, 17/11/2026) ------------------------------------------------------------------------------

/// Les RÉFÉRENTIELS du plan de travail annuel (axes, états d'avancement, sources de financement) sont SEMÉS depuis le domaine : le MODÈLE PROPOSÉ par la Direction
/// (« Modèle proposé le 16/11/2026, à valider », chaque élément marqué « proposition à valider par la Direction ») ; le PLAN lui-même reste VIDE : la clinique saisit le sien. Les identifiants semés sont déterministes : livrés avec le jeu, ils ont la même identité
/// sur tous les postes (pas de doublon à la synchronisation).
void _planTravail(Contexte ctx) {
  ctx.remplacer(d.ptaCollectionAxes, d.ptaSemenceAxes());
  ctx.remplacer(d.ptaCollectionEtats, d.ptaSemenceEtats());
  ctx.remplacer(d.ptaCollectionFinancements, d.ptaSemenceFinancements());
  ctx.remplacer(d.ptaCollectionPlans, const []);
  ctx.remplacer(d.ptaCollectionActions, const []);
}
