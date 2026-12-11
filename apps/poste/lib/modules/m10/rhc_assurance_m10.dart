import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/donnees_navigation.dart';
import '../../core/plages_codes.dart';
import '../../documents/panneau_scan.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/bon_personnel.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m9/assures.dart' show documentsCouverture;
import '../pil/filtres_tableau_bord.dart';
import '../pil/pil_commun.dart';
import 'rhb_commun.dart';
import 'rhc_assurance_service.dart';
import 'rhc_commun.dart';

/// L'ASSURANCE DU PERSONNEL — MODULE M10 (Direction, 06/12/2026) : prise en charge interne à 100 % des agents et de leur famille. HORS recettes, HORS comptabilité,
/// NON FISCALISÉE : un bon n'est pas une facture, il n'appelle jamais l'e-MCF, n'écrit aucune écriture et ne crée aucune créance. Quatre écrans :
/// tableau de bord et suivi, répertoire des agents et ayants droit, fiche de l'agent et de sa famille, émission et registre des bons.
/// Les règles sont au domaine (`rh/assurance_personnel.dart`) ; les écritures passent par [AssurancePersonnelPoste].

const String _regleM10 =
    'Prise en charge interne à 100 %, décidée par la Direction : hors recettes, hors comptabilité, non fiscalisée. Un bon de prise en charge n’est pas une facture : aucun appel e-MCF, aucune écriture, aucune créance. Les valeurs affichées sont statistiques (tarif des actes, coût moyen pondéré des médicaments).';

const List<String> _collections = [colDroitsAssurancePersonnel, colAyantsDroitPersonnel, colBonsPersonnel, 'personnel', 'patients', parCollectionParametres];

/// L'agent choisi au répertoire : la fiche et l'émission s'ouvrent sur lui.
final ValueNotifier<String?> apAgentChoisi = ValueNotifier<String?>(null);

AssurancePersonnelPoste _svc(ContexteEcran c) => AssurancePersonnelPoste(c.magasin);
String _auteur(ContexteEcran c) => acteur(c).nom;
String _date(Object? jour) {
  final d = DateTime.tryParse('${jour ?? ''}');
  return d == null ? '—' : dateFR(d);
}

Widget monoTexte(Object? v) => Text('${v ?? ''}', style: const TextStyle(fontFamily: 'LiberationMono', fontSize: 12, height: 16 / 12));

String _montant(Object? v) => v is num ? money(v) : 'à valoriser';
String _plafond(Object? v) => v is num ? money(v) : 'Illimité';

void _refus(BuildContext ctx, RefusM10 r) => ToastsSigh.afficher(ctx, '${r.code} : ${r.motif}', type: TypeToast.erreur, detail: r.geste, duree: const Duration(seconds: 12));

TonSigh _tonSituation(Object? s) => switch (s) {
      apSituationDepassee => TonSigh.danger,
      apSituationAtteinte || apSituationProche => TonSigh.attention,
      apSituationDisponible => TonSigh.succes,
      _ => TonSigh.neutre,
    };

TonSigh _tonMembre(String s) => s == apMembreActif ? TonSigh.succes : (s == apMembreExpire ? TonSigh.attention : TonSigh.neutre);

List<OptionChamp> _optionsAgents(ContexteEcran c) => [
      for (final e in trierPar(c.magasin.collection('personnel').actives, (e) => '${e['nomComplet']}')) OptionChamp('${e['id']}', '${e['matricule'] ?? ''} — ${e['nomComplet']}'),
    ];

/// Le résumé des réglages en vigueur : ce qui n'est pas réglé se DIT (« aucune limite »), rien n'est inventé.
String _resumeReglages(ReglagesAssurancePersonnel r) => [
      'Plafond annuel : ${r.illimite ? 'illimité (aucun montant réglé)' : '${money(r.plafondAnnuel)} ${r.plafondMode == apPlafondFoyer ? 'par foyer' : 'par bénéficiaire'}'}',
      'conjoints : ${r.quotaConjoints ?? 'aucune limite'}',
      'enfants : ${r.quotaEnfants ?? 'aucune limite'}',
      'âge limite des enfants : ${r.ageLimiteEnfant == null ? 'aucune limite' : '${r.ageLimiteEnfant} ans'}',
      'justificatif : ${r.justificatifExige ? 'exigé' : 'averti (valeur d’attente, à valider)'}',
    ].join(' · ');

Widget _noteReglages(ContexteEcran c) => NoteSigh('${_resumeReglages(_svc(c).reglages(c.aujourdhui))}. Ces limites se règlent aux paramètres (famille « Ressources humaines »), datées.',
    key: const Key('m10ap:reglages'), icone: LucideIcons.slidersHorizontal);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Impression et vérification d'un bon
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le TICKET INTERNE du bon (gabarit du moteur : `lignesBonPersonnel`, QR de contrôle interne) : aperçu puis impression, ou PDF `Bon_M10_<n°>.pdf`.
void apImprimerBon(BuildContext ctx, ContexteEcran c, Fiche bon) {
  c.magasin.journaliser('Édition d’un bon M10', 'M10', 'Bon de prise en charge', '${bon['numero']}', null, {'par': _auteur(c)});
  imprimerBonPersonnel(ctx, _svc(c).entree(bon));
}

Future<void> apTelechargerBon(BuildContext ctx, ContexteEcran c, Fiche bon) async {
  final chemin = await telechargerBonPersonnelPdf(ctx, _svc(c).entree(bon));
  if (chemin != null) c.magasin.journaliser('Téléchargement d’un bon M10', 'M10', 'Bon de prise en charge', '${bon['numero']}', null, {'par': _auteur(c)});
}

/// Le poste peut-il ENREGISTRER L'EXÉCUTION d'un bon ? Le geste réservé `rh_assurance_verifier_bon` (laboratoire, imagerie, pharmacie d'origine), ou le droit d'écrire sur l'écran.
bool apPeutExecuterBon(ContexteEcran c) => gestePeutEcran(c, gesteRhAssuranceVerifierBon) || c.droit.editer;

/// LA VÉRIFICATION D'UN BON M10, réutilisable (écran « Vérifier un bon M10 », modale [apOuvrirVerification] que le laboratoire, l'imagerie et la pharmacie appellent) : lecture du
/// QR interne au lecteur, ou saisie du numéro ; le bon, son statut (valide, annulé, expiré par départ) ; valide, l'exécution s'ENREGISTRE (journalisée) ; sinon elle est
/// BLOQUÉE et le refus est nommé. [lieu] : le poste qui exécute, nommé par l'écran appelant (son service) ; `null` : le profil de l'agent connecté.
class VerificationBonM10 extends StatefulWidget {
  const VerificationBonM10({super.key, required this.c, this.lieu});
  final ContexteEcran c;
  final String? lieu;

  @override
  State<VerificationBonM10> createState() => _EtatVerification();
}

class _EtatVerification extends State<VerificationBonM10> {
  final ControleurFormulaire _ctl = ControleurFormulaire([
    const ChampDef(nom: 'qr', libelle: 'Contenu du QR interne, ou numéro du bon', requis: true, col: ColChamp.plein, aide: 'Lire le QR du ticket au lecteur, ou saisir le numéro du bon.'),
  ], {'qr': ''});
  ({Fiche? bon, String statut, bool executable, String? code, String motif})? _r;
  bool _enregistre = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _verifier({bool executer = false}) {
    final lieu = executer ? (widget.lieu ?? widget.c.role) : null;
    final v = _ctl.valider();
    if (v == null) return;
    final c = widget.c;
    final svc = _svc(c);
    final bon = svc.bonParQr('${v['qr']}');
    final r = svc.verifier(bon, date: c.aujourdhui, lieu: lieu, peutExecuter: apPeutExecuterBon(c), auteur: _auteur(c), saisie: '${v['qr']}'.trim());
    setState(() {
      _r = (bon: bon == null ? null : svc.bons.parId(bon['id']), statut: r.statut, executable: r.executable, code: r.code, motif: r.motif);
      _enregistre = lieu != null && r.executable;
    });
    if (lieu != null && r.executable) ToastsSigh.afficher(context, 'Exécution enregistrée.', type: TypeToast.succes, detail: 'Bon ${bon!['numero']} — $lieu — journalisé.');
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final b = r?.bon;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: FormulaireSigh(controleur: _ctl)),
        const SizedBox(width: 8),
        BoutonSigh(key: const Key('m10ap:verif-ok'), libelle: 'Vérifier', icone: LucideIcons.scanLine, onPressed: () => _verifier()),
      ]),
      if (r != null)
        Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(key: const Key('m10ap:verif-resultat'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              NoteSigh(r.code == null ? '${apLibellesVerification[r.statut]} — ${r.motif}' : '${r.code} : ${r.motif} Exécution bloquée.',
                  key: Key('m10ap:verif-${r.code == apRefusExecutionReservee.code ? 'reserve' : r.statut}'), ton: r.executable ? TonSigh.succes : TonSigh.danger, icone: r.executable ? LucideIcons.badgeCheck : LucideIcons.ban),
              if (b != null) ...[
                const SizedBox(height: 8),
                DescListeSigh([
                  ('Bon', '${b['numero']}'),
                  ('Date', _date('${b['date']}'.substring(0, 10))),
                  ('Agent titulaire', '${b['agent']} — matricule ${b['matricule'] ?? '—'}'),
                  ('Bénéficiaire', b['lien'] == apLienAgent ? 'Lui-même (titulaire)' : '${b['beneficiaire']} (${apLibellesLiens['${b['lien']}']}) — dossier ${b['patientCode'] ?? '—'}'),
                  ('Prestations', [for (final l in (b['lignes'] as List).whereType<Map>()) '${l['designation']} × ${nombre(l['quantite'])} (${l['service']})'].join(' ; ')),
                  ('Valeur statistique', money(apValeurBon(b))),
                  if ((b['executions'] as List? ?? const []).isNotEmpty)
                    ('Exécutions enregistrées', [for (final e in (b['executions'] as List).whereType<Map>()) '${e['lieu']} par ${e['par']}'].join(' ; ')),
                ]),
                // Une commande interdite est ABSENTE : bon non exécutable, ou profil sans le geste.
                if (r.executable && apPeutExecuterBon(widget.c) && !_enregistre) ...[
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: BoutonSigh(
                          key: const Key('m10ap:executer'),
                          libelle: 'Enregistrer l’exécution',
                          icone: LucideIcons.check,
                          taille: TailleBouton.sm,
                          onPressed: () => _verifier(executer: true))),
                ],
              ],
            ])),
    ]);
  }
}

/// « Vérifier un bon » en MODALE : la commande que les écrans du laboratoire, de l'imagerie et de la pharmacie appellent (`apOuvrirVerification(context, c, lieu: 'laboratoire')`).
void apOuvrirVerification(BuildContext ctx, ContexteEcran c, {String? lieu}) => afficherModale<void>(ctx,
    titre: 'Vérifier un bon',
    sousTitre: 'QR de contrôle interne — ce n’est pas un code MECeF',
    taille: TailleModale.md,
    corps: VerificationBonM10(c: c, lieu: lieu),
    pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);

/// `m10-verifier-bon` — « Vérifier un bon M10 » : l'écran des postes qui EXÉCUTENT (laboratoire, imagerie, pharmacie), ouvert par le geste `rh_assurance_verifier_bon`.
class EcranVerifierBonM10 extends StatelessWidget with EcranMaquette {
  const EcranVerifierBonM10({super.key});

  @override
  String get titre => 'Vérifier un bon';
  @override
  String get description => 'Lire le QR interne d’un bon de prise en charge du personnel, ou saisir son numéro : son statut, puis l’enregistrement de son exécution.';
  @override
  String get regle =>
      'Un bon valide s’exécute et l’exécution est enregistrée et journalisée. Un bon annulé, ou expiré par le départ de l’agent, est bloqué : le patient revient au parcours ordinaire (facture normalisée). Le QR est un contrôle interne, jamais un code MECeF.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return CarteSigh(titre: 'Bon de prise en charge du personnel', child: VerificationBonM10(c: c));
  }
}

/// « Clôturer les droits (départ) » : date, motif ; cascade sur les ayants droit.
void apOuvrirCloture(BuildContext ctx, ContexteEcran c, String agentId) {
  final a = c.magasin.collection('personnel').parId(agentId);
  final ctl = ControleurFormulaire(const [
    ChampDef(nom: 'date', libelle: 'Date du départ', type: TypeChamp.date, requis: true),
    ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
  ], {'date': iso(c.aujourdhui), 'motif': ''});
  afficherModale<void>(ctx,
      titre: 'Clôturer les droits (départ)',
      sousTitre: '${a?['nomComplet'] ?? agentId}',
      taille: TailleModale.sm,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const NoteSigh(
            'Les droits de l’agent ET de ses ayants droit sont clos à cette date : plus aucun bon après. Les dossiers médicaux et l’historique des bons sont conservés ; la famille revient au parcours ordinaire (facture normalisée).',
            ton: TonSigh.attention,
            icone: LucideIcons.userX),
        const SizedBox(height: 12),
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('m10ap:cloturer-ok'),
                libelle: 'Clôturer les droits',
                icone: LucideIcons.userX,
                variante: VarianteBouton.attention,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final r = _svc(c).cloturer(agentId, date: '${v['date']}', motif: '${v['motif']}', auteur: _auteur(c));
                  if (r.refus != null) return _refus(ctx, r.refus!);
                  fermer();
                  ToastsSigh.afficher(ctx, 'Droits clos.', type: TypeToast.succes, detail: '${r.membres} ayant(s) droit désactivé(s) à la même date.');
                }),
          ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 1. Tableau de bord & suivi
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranAssuranceTableau extends StatelessWidget with EcranMaquette {
  const EcranAssuranceTableau({super.key});

  @override
  String get titre => 'Assurance du personnel — tableau de bord et suivi';
  @override
  String get description => 'Agents couverts, ayants droit, valeur statistique des soins pris en charge, médicaments cédés au coût moyen pondéré, agents proches ou au-delà du plafond.';
  @override
  String get regle => _regleM10;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return FiltresTableauBord(
        nom: 'assurance-personnel-m10',
        titre: 'Assurance du personnel — suivi',
        ecoute: pilEcoute(c, _collections),
        axes: (c) {
          final lignes = apLignesSuivi(_svc(c).bons.actives);
          final agents = {for (final l in lignes) '${l['agentId']}': '${l['agent']}'};
          return [
            tbChoix('agent', 'Agent', 'Tous les agents', agents.keys, etiquette: (k) => agents[k] ?? k),
            tbChoix('lien', 'Lien', 'Tous les liens', tbDistincts(lignes, 'lien'), etiquette: (k) => apLibellesLiens[k] ?? k),
            tbChoix('service', 'Service', 'Tous les services', tbDistincts(lignes, 'service')),
            tbChoix('statutBon', 'Statut du bon', 'Tous les statuts', tbDistincts(lignes, 'statutBon'), etiquette: (k) => apLibellesStatutsBon[k] ?? k),
          ];
        },
        construire: (context, filtre, sortie) {
          final svc = _svc(c);
          final auj = c.aujourdhui;
          final toutes = apLignesSuivi(svc.bons.actives);
          final lignes = [
            for (final l in toutes)
              if (filtre.dansPeriode(l['date']) && filtre.egal('agent', l['agentId']) && filtre.egal('lien', l['lien']) && filtre.egal('service', l['service']) && filtre.egal('statutBon', l['statutBon'])) l
          ];
          final t = apTotauxSuivi(lignes);
          final mois = apTotauxSuivi(toutes.where((l) => l['mois'] == iso(auj).substring(0, 7)));
          final annee = apTotauxSuivi(toutes.where((l) => '${l['date']}'.startsWith('${auj.year}-')));
          final rep = svc.repertoire(auj);
          final couverts = rep.where((r) => r['droits'] == apDroitsOuverts && r['statutContrat'] != 'archive').toList();
          final proches = rep.where((r) => r['situation'] == apSituationProche || r['situation'] == apSituationAtteinte).toList();
          final audela = rep.where((r) => r['situation'] == apSituationDepassee).toList();
          final reglages = svc.reglages(auj);
          final moisTries = t.parMois.keys.toList()..sort();
          sortie.serie('Valeur par mois', [for (final k in moisTries) rhcMois(k)], 'FCFA', [for (final k in moisTries) t.parMois[k]!]);
          return rhbEspace([
            _noteReglages(c),
            KpiGrilleSigh(
                kpis: sortie.kpis([
              KpiSigh(libelle: 'Agents couverts', valeur: nombre(couverts.length), icone: LucideIcons.shieldCheck, indice: 'sur ${nombre(rep.length)} à la liste du personnel'),
              KpiSigh(libelle: 'Ayants droit actifs', valeur: nombre(couverts.fold<int>(0, (a, r) => a + (r['ayantsDroitActifs'] as int))), icone: LucideIcons.users, ton: TonSigh.info),
              KpiSigh(libelle: 'Valeur des soins (filtre)', valeur: money(t.valeur), icone: LucideIcons.heartHandshake, ton: TonSigh.succes, indice: '${nombre(t.bons)} bon(s) · ni recette, ni créance'),
              KpiSigh(libelle: 'Médicaments cédés au PAMP', valeur: money(t.medicaments), icone: LucideIcons.pill, ton: TonSigh.neutre, indice: 'Actes au tarif : ${money(t.actes)}'),
              KpiSigh(libelle: 'Valeur du mois', valeur: money(mois.valeur), icone: LucideIcons.calendar, indice: moisAnnee(auj)),
              KpiSigh(libelle: 'Valeur de l’année', valeur: money(annee.valeur), icone: LucideIcons.calendarRange, indice: '${auj.year}'),
              KpiSigh(
                  libelle: 'Proches du plafond',
                  valeur: reglages.illimite ? '—' : nombre(proches.length),
                  icone: LucideIcons.gauge,
                  ton: TonSigh.attention,
                  indice: reglages.illimite ? 'Aucun plafond réglé' : (reglages.seuilAlertePct == null ? 'Aucun seuil d’alerte réglé : plafond atteint seulement' : 'À partir de ${reglages.seuilAlertePct} % du plafond')),
              KpiSigh(libelle: 'Au-delà du plafond', valeur: reglages.illimite ? '—' : nombre(audela.length), icone: LucideIcons.triangleAlert, ton: TonSigh.danger, indice: reglages.illimite ? 'Aucun plafond réglé' : 'Par dérogation'),
            ])),
            if (t.aValoriser > 0)
              NoteSigh('${nombre(t.aValoriser)} prestation(s) sans prix connu : leur valeur n’est pas comptée, elle n’est pas nulle.', ton: TonSigh.attention, icone: LucideIcons.hourglass),
            Wrap(spacing: 8, runSpacing: 8, children: [
              BoutonSigh(
                  key: const Key('m10ap:etat-agents'),
                  libelle: 'État de consommation par agent',
                  icone: LucideIcons.printer,
                  taille: TailleBouton.sm,
                  onPressed: () => _imprimerEtat(context, c, lignes, filtre.enForce())),
              if (c.ouvre?.call(DonneesNavigation.ecranPrisesEnChargePersonnel) ?? false)
                BoutonSigh(
                    libelle: 'Prises en charge du personnel (caisse)',
                    icone: LucideIcons.receipt,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => c.aller(DonneesNavigation.ecranPrisesEnChargePersonnel)),
            ]),
            if (proches.isNotEmpty || audela.isNotEmpty)
              CarteSigh(
                  titre: 'Agents proches ou au-delà du plafond',
                  sansRemplissage: true,
                  child: MiniTableauSigh(key: const Key('m10ap:plafonds'), colonnes: [
                    ColonneMini('Matricule', (r) => '${r['matricule'] ?? '—'}'),
                    ColonneMini('Agent', (r) => '${r['agent']}'),
                    ColonneMini('Plafond', (r) => _plafond(r['plafond']), droite: true),
                    ColonneMini('Consommé', (r) => money(r['consomme']), droite: true),
                    ColonneMini('Solde', (r) => _plafond(r['solde']), droite: true),
                    ColonneMini('Situation', (r) => '${apLibellesSituation[r['situation']]}', rendu: (r) => BadgeSigh('${apLibellesSituation[r['situation']]}', ton: _tonSituation(r['situation']))),
                  ], lignes: [
                    ...audela,
                    ...proches
                  ])),
            TableauSigh(
              key: const Key('m10ap:suivi'),
              titre: 'Prestations prises en charge (bons M10)',
              lignes: lignes,
              taillePage: 20,
              triInitial: 'date',
              sensInitial: 'desc',
              nomExport: 'assurance-personnel-suivi',
              proposerImport: false,
              messageVide: 'Aucun bon de prise en charge sur ces filtres.',
              colonnes: [
                ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (l) => _date(l['date']), valeurExport: (l) => l['date']),
                const ColonneTableau(cle: 'numero', libelle: 'N° du bon', sansCoupure: true),
                const ColonneTableau(cle: 'agent', libelle: 'Agent'),
                ColonneTableau(cle: 'lien', libelle: 'Lien', texte: (l) => apLibellesLiens['${l['lien']}'] ?? '${l['lien']}'),
                const ColonneTableau(cle: 'beneficiaire', libelle: 'Bénéficiaire'),
                const ColonneTableau(cle: 'service', libelle: 'Service'),
                const ColonneTableau(cle: 'designation', libelle: 'Prestation'),
                ColonneTableau(cle: 'quantite', libelle: 'Qté', droite: true, texte: (l) => nombre(l['quantite'])),
                ColonneTableau(cle: 'valeur', libelle: 'Valeur statistique', droite: true, texte: (l) => _montant(l['valeur']), valeurExport: (l) => valeurExportNombre(l['valeur'])),
                ColonneTableau(
                    cle: 'statutBon',
                    libelle: 'Statut',
                    texte: (l) => apLibellesStatutsBon['${l['statutBon']}'] ?? '${l['statutBon']}',
                    rendu: (_, l) => BadgeSigh(apLibellesStatutsBon['${l['statutBon']}'] ?? '${l['statutBon']}', ton: l['statutBon'] == apBonAnnule ? TonSigh.neutre : TonSigh.succes)),
              ],
            ),
          ]);
        });
  }

  /// L'ÉTAT DE CONSOMMATION PAR AGENT, imprimé : bons, actes au tarif, médicaments au PAMP, valeur ; les bons annulés n'y entrent pas.
  void _imprimerEtat(BuildContext ctx, ContexteEcran c, List<Fiche> lignes, List<(String, String)> filtres) {
    final parAgent = <String, List<Fiche>>{};
    for (final l in lignes) {
      (parAgent['${l['agentId']}'] ??= []).add(l);
    }
    final etat = trierPar([
      for (final e in parAgent.entries)
        () {
          final t = apTotauxSuivi(e.value);
          return <String, Object?>{'matricule': e.value.first['matricule'] ?? '—', 'agent': e.value.first['agent'], 'bons': t.bons, 'actes': t.actes, 'medicaments': t.medicaments, 'valeur': t.valeur};
        }()
    ], (l) => l['valeur'], descendant: true);
    final t = apTotauxSuivi(lignes);
    c.magasin.journaliser('Édition de l’état de consommation', 'M10', 'Assurance du personnel', 'État par agent', null, {'agents': etat.length, 'par': _auteur(c)});
    afficherApercu(
        ctx,
        rhbPiece(c,
            titre: 'Assurance du personnel — état de consommation par agent',
            sousTitre: 'Prise en charge interne à 100 % — non fiscalisée — hors comptabilité',
            filtres: filtres.isEmpty ? const [('Filtre', 'aucun')] : filtres,
            cartouche: [
              ('Agents', nombre(etat.length)),
              ('Bons', nombre(t.bons)),
              ('Valeur statistique', money(t.valeur)),
              ('Établi par', _auteur(c)),
              ('Date d’édition', dateFR(c.aujourdhui)),
            ],
            blocs: [
              BlocTableau(TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Matricule', valeur: (r) => r['matricule']),
                ColonneEtat(libelle: 'Agent', valeur: (r) => r['agent']),
                ColonneEtat(libelle: 'Bons', valeur: (r) => nombre(r['bons']), droite: true, somme: (r) => r['bons'] as num),
                ColonneEtat(libelle: 'Actes (tarif)', valeur: (r) => rhcMontant(r['actes']), droite: true, somme: (r) => r['actes'] as num),
                ColonneEtat(libelle: 'Médicaments (PAMP)', valeur: (r) => rhcMontant(r['medicaments']), droite: true, somme: (r) => r['medicaments'] as num),
                ColonneEtat(libelle: 'Valeur', valeur: (r) => rhcMontant(r['valeur']), droite: true, somme: (r) => r['valeur'] as num),
              ], lignes: etat)),
              const BlocTexte(
                  'Les soins du personnel et de ses ayants droit sont pris en charge à 100 % par l’établissement. Ils ne constituent ni une recette ni une créance et ne donnent lieu à aucune écriture comptable ni à aucune facture normalisée. Les valeurs portées au présent état sont statistiques.',
                  italique: true),
            ],
            signatures: [rhbSignDaf, rhbSignDm]));
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 2. Répertoire des agents & ayants droit
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranAssuranceRepertoire extends StatelessWidget with EcranMaquette {
  const EcranAssuranceRepertoire({super.key});

  @override
  String get titre => 'Assurance du personnel — agents et ayants droit';
  @override
  String get description => 'Le répertoire suit la liste du personnel : ayants droit actifs, plafond, consommé, solde et statut des droits de chaque agent.';
  @override
  String get regle => _regleM10;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: pilEcoute(c, _collections),
        builder: (context, _) {
          final lignes = _svc(c).repertoire(c.aujourdhui);
          List<OptionChamp> distincts(String champ, [String Function(String)? lib]) {
            final v = {for (final l in lignes) if ('${l[champ] ?? ''}'.isNotEmpty) '${l[champ]}'}.toList()..sort();
            return [for (final x in v) OptionChamp(x, lib?.call(x) ?? x)];
          }

          return rhbEspace([
            _noteReglages(c),
            const NoteSigh('Ce répertoire ne se saisit pas : il suit la liste du personnel. Un agent s’ajoute ou se retire au registre du personnel ; ici se règlent ses droits et sa famille.',
                icone: LucideIcons.refreshCw),
            TableauSigh(
              key: const Key('m10ap:repertoire'),
              titre: 'Agents et ayants droit',
              lignes: lignes,
              taillePage: 25,
              triInitial: 'agent',
              nomExport: 'assurance-personnel-repertoire',
              proposerImport: false,
              rechercheExtra: (r) => '${r['matricule']} ${r['agent']} ${r['service']} ${r['fonction']}',
              filtres: [
                filtreService(existants: [for (final l in lignes) l['service']]),
                FiltreTableau(nom: 'fonction', libelle: 'Fonction', options: distincts('fonction')),
                FiltreTableau(nom: 'statutContrat', libelle: 'Statut du contrat', options: distincts('statutContrat', tbLibelleCode)),
                FiltreTableau(nom: 'situation', libelle: 'Situation de plafond', options: distincts('situation', (x) => apLibellesSituation[x] ?? x)),
                FiltreTableau(nom: 'droits', libelle: 'Droits', options: distincts('droits', (x) => apLibellesDroits[x] ?? x)),
              ],
              colonnes: [
                ColonneTableau(cle: 'matricule', libelle: 'Matricule', sansCoupure: true, rendu: (_, r) => monoTexte('${r['matricule'] ?? '—'}')),
                ColonneTableau(cle: 'agent', libelle: 'Agent', texte: (r) => '${r['agent']}', rendu: (_, r) => rhcDeuxLignes('${r['agent']}', '${r['service'] ?? '—'} · ${r['fonction'] ?? '—'}')),
                ColonneTableau(cle: 'ayantsDroitActifs', libelle: 'Ayants droit actifs', droite: true, texte: (r) => nombre(r['ayantsDroitActifs'])),
                ColonneTableau(cle: 'plafond', libelle: 'Plafond', droite: true, texte: (r) => _plafond(r['plafond']), valeurExport: (r) => r['plafond'] ?? 'Illimité'),
                ColonneTableau(cle: 'consomme', libelle: 'Consommé', droite: true, texte: (r) => money(r['consomme']), valeurExport: (r) => valeurExportNombre(r['consomme'])),
                ColonneTableau(cle: 'solde', libelle: 'Solde', droite: true, texte: (r) => _plafond(r['solde']), valeurExport: (r) => r['solde'] ?? 'Illimité'),
                ColonneTableau(
                    cle: 'droits',
                    libelle: 'Statut',
                    texte: (r) => r['droits'] == apDroitsClos ? 'Droits clos le ${_date(r['clotureLe'])}' : '${apLibellesSituation[r['situation']]}',
                    rendu: (_, r) => r['droits'] == apDroitsClos
                        ? BadgeSigh('Droits clos le ${_date(r['clotureLe'])}', ton: TonSigh.neutre)
                        : BadgeSigh(r['situation'] == apSituationIllimitee ? 'Couvert' : '${apLibellesSituation[r['situation']]}', ton: r['situation'] == apSituationIllimitee ? TonSigh.succes : _tonSituation(r['situation']))),
              ],
              actionsLigne: (ctx, r) => [
                BoutonIcone(
                    icone: LucideIcons.folderOpen,
                    libelle: 'Ouvrir la fiche de l’agent et de sa famille',
                    onPressed: () {
                      apAgentChoisi.value = '${r['agentId']}';
                      c.aller(DonneesNavigation.ecranAssuranceFiche);
                    }),
                // Une commande interdite est ABSENTE : la clôture exige le droit d'annuler sur l'écran, et des droits encore ouverts.
                if (c.droit.annuler && r['clotureLe'] == null)
                  BoutonIcone(icone: LucideIcons.userX, libelle: 'Clôturer les droits (départ)', onPressed: () => apOuvrirCloture(context, c, '${r['agentId']}')),
              ],
            ),
          ]);
        });
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 3. Fiche agent & famille
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranAssuranceFiche extends StatefulWidget with EcranMaquette {
  const EcranAssuranceFiche({super.key});

  @override
  String get titre => 'Assurance du personnel — fiche agent et famille';
  @override
  String get description => 'Identité et droits de l’agent, membres de sa famille (chacun avec son dossier patient et son justificatif), historique de ses bons.';
  @override
  String get regle => _regleM10;

  @override
  State<EcranAssuranceFiche> createState() => _EtatFiche();
}

class _EtatFiche extends State<EcranAssuranceFiche> {
  ControleurFormulaire? _ctl;

  @override
  void dispose() {
    _ctl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (_ctl == null) {
      final options = _optionsAgents(c);
      final voulu = apAgentChoisi.value;
      _ctl = ControleurFormulaire([ChampDef(nom: 'agent', libelle: 'Agent', type: TypeChamp.select, recherche: true, col: ColChamp.plein, options: options)],
          {'agent': options.any((o) => o.valeur == voulu) ? voulu : (options.isEmpty ? '' : options.first.valeur)});
      _ctl!.addListener(() => apAgentChoisi.value = '${_ctl!['agent'] ?? ''}');
    }
    return ListenableBuilder(
        listenable: Listenable.merge([pilEcoute(c, [..._collections, 'documentsPatient']), _ctl!]),
        builder: (context, _) {
          final svc = _svc(c);
          final agentId = '${_ctl!['agent'] ?? ''}';
          final a = svc.agent(agentId);
          return rhbEspace([
            CarteSigh(
                child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 512, minWidth: 280), child: FormulaireSigh(controleur: _ctl!)),
              BoutonSigh(libelle: 'Retour au répertoire', icone: LucideIcons.arrowLeft, variante: VarianteBouton.secondaire, onPressed: () => c.aller(DonneesNavigation.ecranAssuranceRepertoire)),
            ])),
            if (a == null) const CarteSigh(child: VideSigh('Aucun agent à la liste du personnel.', icone: LucideIcons.users)) else ..._corps(context, c, svc, a),
          ]);
        });
  }

  List<Widget> _corps(BuildContext context, ContexteEcran c, AssurancePersonnelPoste svc, Fiche a) {
    final auj = c.aujourdhui;
    final agentId = '${a['id']}';
    final droits = svc.droitsDe(agentId);
    final dossier = svc.dossierDe(agentId);
    final reglages = svc.reglages(auj);
    final ouverts = apDroitsA(droits, iso(auj)).ouverts;
    final famille = svc.famille(agentId);
    final patients = c.magasin.collection('patients');
    final s = apSituationAgent(reglages: reglages, bons: svc.bons.actives, agentId: agentId, patientIds: [if (dossier != null) '${dossier['id']}', for (final m in famille) '${m['patientId']}'], annee: auj.year);
    final bons = [for (final b in svc.bons.actives) if (b['agentId'] == agentId) b];
    final ecrit = c.droit.editer && ouverts;
    return [
      CarteSigh(
          titre: 'Identité et droits',
          actions: [
            BadgeSigh(ouverts ? 'Couvert' : 'Droits clos', key: const Key('m10ap:fiche-statut'), ton: ouverts ? TonSigh.succes : TonSigh.neutre),
            if (ecrit) ...[
              const SizedBox(width: 8),
              BoutonSigh(key: const Key('m10ap:droits'), libelle: 'Dossier et couverture', icone: LucideIcons.pencil, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _reglerDroits(context, c, a)),
            ],
            if (c.droit.annuler && droits?['clotureLe'] == null) ...[
              const SizedBox(width: 8),
              BoutonSigh(
                  key: const Key('m10ap:cloturer'),
                  libelle: 'Clôturer les droits (départ)',
                  icone: LucideIcons.userX,
                  taille: TailleBouton.sm,
                  variante: VarianteBouton.attention,
                  onPressed: () => apOuvrirCloture(context, c, agentId)),
            ],
          ],
          child: DescListeSigh([
            ('Agent', '${a['nomComplet']}'),
            ('Matricule', '${a['matricule'] ?? '—'}'),
            ('Service et fonction', '${a['service'] ?? '—'} · ${a['poste'] ?? a['fonction'] ?? '—'}'),
            ('Dossier patient lié', dossier == null ? 'Aucun dossier lié : l’agent ne peut pas recevoir de bon pour lui-même' : '${dossier['code']} — ${dossier['nom']} ${dossier['prenom'] ?? ''}'),
            ('Début de couverture', droits?['debutCouverture'] == null ? 'Non renseigné (couvert sans date de début)' : _date(droits!['debutCouverture'])),
            ('Plafond annuel', reglages.illimite ? 'Illimité (aucun montant réglé)' : '${money(reglages.plafondAnnuel)} — ${apLibellesPlafond[reglages.plafondMode]}'),
            ('Consommé en ${auj.year}', money(apConsommation(svc.bons.actives, agentId: agentId, annee: auj.year))),
            ('Solde', s.solde == null ? 'Illimité' : '${money(s.solde)} — ${apLibellesSituation[s.etat]}'),
            if (droits?['clotureLe'] != null) ('Droits clos', 'le ${_date(droits!['clotureLe'])} par ${droits['cloturePar']} — ${droits['clotureMotif']}'),
          ])),
      CarteSigh(
          titre: 'Membres de la famille',
          sansRemplissage: true,
          actions: [
            if (ecrit) BoutonSigh(key: const Key('m10ap:ajouter-membre'), libelle: 'Ajouter un ayant droit', icone: LucideIcons.userPlus, taille: TailleBouton.sm, onPressed: () => _ajouterMembre(context, c, a)),
          ],
          child: MiniTableauSigh(
              key: const Key('m10ap:famille'),
              vide: 'Aucun ayant droit déclaré.',
              colonnes: [
                ColonneMini('Nom', (m) => '${m['nom']}'),
                ColonneMini('Âge', (m) => '${m['age']}', droite: true),
                ColonneMini('Lien', (m) => '${m['lienLibelle']}'),
                ColonneMini('Dossier patient', (m) => '${m['code']}', rendu: (m) => monoTexte('${m['code']}')),
                ColonneMini('Justificatif', (m) => '${m['justificatif']}',
                    rendu: (m) => m['justifie'] == true ? Text('${m['justificatif']}') : BadgeSigh('${m['justificatif']}', ton: TonSigh.attention)),
                ColonneMini('Statut', (m) => '${m['statutLibelle']}', rendu: (m) => BadgeSigh('${m['statutLibelle']}', ton: _tonMembre('${m['statutMembre']}'))),
                ColonneMini('', (m) => '', rendu: (m) {
                  final membre = svc.membres.parId(m['id']);
                  if (membre == null) return const SizedBox.shrink();
                  return Row(mainAxisSize: MainAxisSize.min, children: [
                    if (membre['documentId'] != null)
                      BoutonIcone(
                          icone: LucideIcons.paperclip,
                          libelle: 'Voir le justificatif',
                          onPressed: () => afficherModale<void>(context,
                              titre: 'Justificatif — ${m['nom']}',
                              taille: TailleModale.lg,
                              corps: PanneauScan(famille: docFamillePatient, ficheId: membre['documentId'], peutDeposer: c.droit.editer, peutRetirer: false))),
                    if (c.droit.editer && membre['documentId'] == null && membre['desactiveLe'] == null)
                      BoutonIcone(icone: LucideIcons.filePlus2, libelle: 'Joindre le justificatif', onPressed: () => _joindre(context, c, membre)),
                    if (c.droit.annuler && membre['desactiveLe'] == null)
                      BoutonIcone(icone: LucideIcons.userMinus, libelle: 'Désactiver cet ayant droit', onPressed: () => _desactiver(context, c, membre, '${m['nom']}')),
                  ]);
                }),
              ],
              lignes: [
                for (final m in famille)
                  () {
                    final p = patients.parId(m['patientId']);
                    final st = svc.statutMembre(m, auj);
                    final age = apAge(p?['dateNaissance'], iso(auj));
                    final limite = m['lien'] == apLienEnfant ? apDateLimiteAge(p?['dateNaissance'], reglages.ageLimiteEnfant) : null;
                    final doc = m['documentId'] != null;
                    return <String, Object?>{
                      'id': m['id'],
                      'nom': p == null ? '—' : '${p['nom']} ${p['prenom'] ?? ''}'.trim(),
                      'age': age == null ? 'Non calculable' : '$age ans',
                      'lienLibelle': apLibellesLiens['${m['lien']}'] ?? m['lien'],
                      'code': p?['code'] ?? '—',
                      'justifie': doc && '${m['justificatifIntitule'] ?? ''}'.isNotEmpty,
                      'justificatif': '${m['justificatifIntitule'] ?? ''}'.isEmpty ? 'Manquant' : (doc ? m['justificatifIntitule'] : '${m['justificatifIntitule']} (fichier manquant)'),
                      'statutMembre': st,
                      'statutLibelle': st == apMembreExpire && limite != null
                          ? 'Expiré le ${_date(limite)} (limite d’âge)'
                          : (st == apMembreDesactive ? 'Désactivé le ${_date(m['desactiveLe'])}' : (limite != null ? 'Actif jusqu’au ${_date(limite)}' : apLibellesStatutsMembre[st])),
                    };
                  }()
              ])),
      TableauSigh(
        key: const Key('m10ap:historique'),
        titre: 'Historique des bons',
        lignes: bons,
        taillePage: 10,
        triInitial: 'date',
        sensInitial: 'desc',
        nomExport: 'assurance-personnel-bons-agent',
        proposerImport: false,
        messageVide: 'Aucun bon de prise en charge pour cet agent.',
        colonnes: _colonnesBons,
        actionsLigne: (ctx, b) => [
          BoutonIcone(icone: LucideIcons.printer, libelle: 'Réimprimer le ticket interne', onPressed: () => apImprimerBon(context, c, b)),
          BoutonIcone(icone: LucideIcons.fileDown, libelle: 'Télécharger le bon (PDF)', onPressed: () => apTelechargerBon(context, c, b)),
        ],
      ),
    ];
  }

  void _reglerDroits(BuildContext ctx, ContexteEcran c, Fiche a) {
    final svc = _svc(c);
    final agentId = '${a['id']}';
    final dossier = svc.dossierDe(agentId);
    final libres = [for (final p in c.magasin.collection('patients').actives) if ('${p['personnelId'] ?? ''}'.isEmpty) p];
    final ctl = ControleurFormulaire([
      if (dossier == null)
        ChampDef(
            nom: 'patientId',
            libelle: 'Dossier patient de l’agent',
            type: TypeChamp.select,
            recherche: true,
            col: ColChamp.plein,
            options: [const OptionChamp('', '— Aucun dossier lié —'), for (final p in libres) OptionChamp('${p['id']}', '${p['code']} — ${p['nom']} ${p['prenom'] ?? ''}')],
            aide: 'Le dossier de l’agent lui-même. S’il n’existe pas, l’ouvrir au répertoire des patients.'),
      const ChampDef(nom: 'debutCouverture', libelle: 'Début de couverture', type: TypeChamp.date, aide: 'Aucun bon avant cette date. Vide : couvert sans date de début.'),
    ], {'patientId': '', 'debutCouverture': '${svc.droitsDe(agentId)?['debutCouverture'] ?? ''}'});
    afficherModale<void>(ctx,
        titre: 'Dossier et couverture',
        sousTitre: '${a['nomComplet']}',
        taille: TailleModale.md,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('m10ap:droits-ok'),
                  libelle: 'Enregistrer',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final debut = '${v['debutCouverture'] ?? ''}';
                    final r = svc.reglerDroits(agentId, patientId: '${v['patientId'] ?? ''}', debutCouverture: debut.isEmpty ? null : debut, auteur: _auteur(c));
                    if (r != null) return _refus(ctx, r);
                    fermer();
                    ToastsSigh.afficher(ctx, 'Droits de l’agent enregistrés.', type: TypeToast.succes);
                  }),
            ]);
  }

  /// « Ajouter un ayant droit » : le dossier patient du membre (choisi, ou CRÉÉ RAPIDEMENT ici : M10-FAM-01), son lien, son justificatif.
  void _ajouterMembre(BuildContext ctx, ContexteEcran c, Fiche a) {
    final svc = _svc(c);
    final agentId = '${a['id']}';
    final patients = c.magasin.collection('patients');
    bool creation(Map<String, Object?> v) => '${v['patientId'] ?? ''}' == _nouveau;
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'lien', libelle: 'Lien avec l’agent', type: TypeChamp.select, requis: true, options: [OptionChamp(apLienConjoint, apLibellesLiens[apLienConjoint]!), OptionChamp(apLienEnfant, apLibellesLiens[apLienEnfant]!)]),
      ChampDef(nom: 'patientId', libelle: 'Dossier patient du membre', type: TypeChamp.select, recherche: true, requis: true, options: [
        const OptionChamp(_nouveau, '+ Créer un dossier patient (création rapide)'),
        for (final p in patients.actives)
          if ('${p['personnelId'] ?? ''}' != agentId) OptionChamp('${p['id']}', '${p['code']} — ${p['nom']} ${p['prenom'] ?? ''}'),
      ]),
      ChampDef(nom: 'nom', libelle: 'Nom', condition: _siNouveau, requisSi: creation),
      ChampDef(nom: 'prenom', libelle: 'Prénom', condition: _siNouveau, requisSi: creation),
      ChampDef(nom: 'sexe', libelle: 'Sexe', type: TypeChamp.select, condition: _siNouveau, requisSi: creation, options: const [OptionChamp('F', 'Féminin'), OptionChamp('M', 'Masculin')]),
      ChampDef(nom: 'dateNaissance', libelle: 'Date de naissance', type: TypeChamp.date, condition: _siNouveau),
      const ChampDef(nom: 'justificatifIntitule', libelle: 'Justificatif : intitulé de la pièce', col: ColChamp.plein, aide: 'Acte de mariage, acte de naissance, livret de famille…'),
    ], {'lien': '', 'patientId': '', 'nom': '', 'prenom': '', 'sexe': '', 'dateNaissance': '', 'justificatifIntitule': ''});
    afficherModale<void>(ctx,
        titre: 'Ajouter un ayant droit',
        sousTitre: '${a['nomComplet']}',
        taille: TailleModale.md,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          FormulaireSigh(controleur: ctl),
          const SizedBox(height: 8),
          const NoteSigh('Le fichier du justificatif se numérise à « Documents numérisés » du dossier patient du membre ; il se rattache ensuite à cette fiche (commande « Joindre le justificatif »).',
              icone: LucideIcons.scanLine),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('m10ap:membre-ok'),
                  libelle: 'Ajouter',
                  icone: LucideIcons.userPlus,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    var patientId = '${v['patientId']}';
                    VoidCallback? annulerDossier;
                    if (patientId == _nouveau) {
                      // CRÉATION RAPIDE : un dossier patient propre au membre, au prochain code de dossier ; archivé (RG-14) si l'ajout est ensuite refusé.
                      final ins = patients.inserer({
                        'statut': 'actif',
                        'code': PlagesCodes.de(c.magasin).prochainCode(patients.toutes, c.aujourdhui),
                        'dateCreation': iso(c.aujourdhui),
                        ...patTransformerPatient({'nom': '${v['nom']}'.trim(), 'prenom': '${v['prenom']}'.trim(), 'sexe': v['sexe'], 'dateNaissance': v['dateNaissance'] ?? '', 'naissanceConnue': 'date'}, null, c.aujourdhui, auteur: _auteur(c)),
                        'origineDossier': 'Ayant droit du personnel (M10)',
                        'assure': false,
                        '_creePar': _auteur(c),
                        '_creeLe': c.aujourdhui.toIso8601String(),
                      }, prefixe: 'PAT');
                      patientId = '${ins.fiche['id']}';
                      annulerDossier = ins.annuler;
                    }
                    final r = svc.ajouterMembre(agentId, {'patientId': patientId, 'lien': v['lien'], 'justificatifIntitule': v['justificatifIntitule']}, date: c.aujourdhui, auteur: _auteur(c));
                    if (r.refus != null) {
                      annulerDossier?.call();
                      return _refus(ctx, r.refus!);
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Ayant droit ajouté.', type: TypeToast.succes);
                    for (final w in r.avertissements) {
                      ToastsSigh.afficher(ctx, 'Justificatif à compléter.', type: TypeToast.attention, detail: w);
                    }
                  }),
            ]);
  }

  static const String _nouveau = '__nouveau__';
  static const ({String controle, List<String> quand}) _siNouveau = (controle: 'patientId', quand: [_nouveau]);

  /// Rattache une pièce DÉJÀ numérisée au dossier patient du membre (la numérisation existante, jamais une seconde).
  void _joindre(BuildContext ctx, ContexteEcran c, Fiche membre) {
    final p = c.magasin.collection('patients').parId(membre['patientId']);
    final documents = p == null ? const <Fiche>[] : documentsCouverture(c, p);
    if (documents.isEmpty) {
      ToastsSigh.afficher(ctx, 'M10_FAM_03_AUCUNE_PIECE : aucune pièce numérisée au dossier patient de ce membre.',
          type: TypeToast.attention, detail: 'Numériser d’abord la pièce à « Documents numérisés » du dossier ${p?['code'] ?? ''}, puis la rattacher ici.', duree: const Duration(seconds: 10));
      return;
    }
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'justificatifIntitule', libelle: 'Intitulé de la pièce', requis: true, col: ColChamp.plein),
      ChampDef(nom: 'documentId', libelle: 'Pièce numérisée', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [for (final d in documents) OptionChamp('${d['id']}', '${d['type'] ?? 'Document'} — ${patTitreAffiche(d)}')]),
    ], {'justificatifIntitule': '${membre['justificatifIntitule'] ?? ''}', 'documentId': ''});
    afficherModale<void>(ctx,
        titre: 'Joindre le justificatif',
        taille: TailleModale.sm,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Joindre',
                  icone: LucideIcons.paperclip,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    _svc(c).membres.mettreAJour(membre['id'], {'justificatifIntitule': '${v['justificatifIntitule']}'.trim(), 'documentId': v['documentId']});
                    fermer();
                    ToastsSigh.afficher(ctx, 'Justificatif rattaché.', type: TypeToast.succes);
                  }),
            ]);
  }

  Future<void> _desactiver(BuildContext ctx, ContexteEcran c, Fiche membre, String nom) async {
    final motif = await confirmerAvecMotif(ctx,
        titre: 'Désactiver cet ayant droit ?',
        message: '$nom ne recevra plus de bon à partir d’aujourd’hui. Son dossier patient et l’historique de ses bons sont conservés.',
        libelleOk: 'Désactiver',
        dangereux: true);
    if (motif == null || !ctx.mounted) return;
    final r = _svc(c).desactiverMembre(membre, date: c.aujourdhui, motif: motif, auteur: _auteur(c));
    if (r != null) return _refus(ctx, r);
    ToastsSigh.afficher(ctx, 'Ayant droit désactivé.', type: TypeToast.succes);
  }
}

final List<ColonneTableau> _colonnesBons = [
  ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (b) => _date('${b['date']}'.length >= 10 ? '${b['date']}'.substring(0, 10) : b['date']), valeurExport: (b) => b['date']),
  ColonneTableau(cle: 'numero', libelle: 'N° du bon', sansCoupure: true, rendu: (_, b) => monoTexte('${b['numero']}')),
  ColonneTableau(cle: 'agent', libelle: 'Agent', texte: (b) => '${b['agent']}', rendu: (_, b) => rhcDeuxLignes('${b['agent']}', 'Matricule ${b['matricule'] ?? '—'}')),
  ColonneTableau(cle: 'beneficiaire', libelle: 'Bénéficiaire', texte: (b) => b['lien'] == apLienAgent ? 'Lui-même (titulaire)' : '${b['beneficiaire']} (${apLibellesLiens['${b['lien']}']})'),
  const ColonneTableau(cle: 'service', libelle: 'Service'),
  ColonneTableau(cle: 'valeur', libelle: 'Valeur statistique', droite: true, texte: (b) => money(apValeurBon(b)), valeurExport: (b) => valeurExportNombre(apValeurBon(b))),
  ColonneTableau(
      cle: 'statutBon',
      libelle: 'Statut',
      texte: (b) => '${apLibellesStatutsBon['${b['statutBon']}'] ?? b['statutBon']}${b['derogation'] != null ? ' — dérogation' : ''}',
      rendu: (_, b) => Wrap(spacing: 4, runSpacing: 4, children: [
            BadgeSigh(apLibellesStatutsBon['${b['statutBon']}'] ?? '${b['statutBon']}', ton: b['statutBon'] == apBonAnnule ? TonSigh.neutre : TonSigh.succes),
            if (b['derogation'] != null) const BadgeSigh('Dérogation', ton: TonSigh.attention),
          ])),
];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 4. Émission & registre des bons M10
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranAssuranceBons extends StatefulWidget with EcranMaquette {
  const EcranAssuranceBons({super.key});

  @override
  String get titre => 'Assurance du personnel — émission et registre des bons';
  @override
  String get description => 'Rechercher l’agent ou l’ayant droit, lire ses droits et son solde, porter les actes et les produits, valider : un bon interne, jamais une facture.';
  @override
  String get regle => _regleM10;

  @override
  State<EcranAssuranceBons> createState() => _EtatBons();
}

class _EtatBons extends State<EcranAssuranceBons> {
  ControleurFormulaire? _ctl, _ligne, _benef;
  final List<({PrestationM10 prestation, num quantite})> _lignes = [];
  List<PrestationM10> _prestations = const [];
  String _agent = '';

  @override
  void dispose() {
    _ctl?.dispose();
    _ligne?.dispose();
    _benef?.dispose();
    super.dispose();
  }

  static const String _titulaire = '__agent__';

  List<OptionChamp> _beneficiaires(ContexteEcran c, String agentId) {
    final svc = _svc(c);
    final patients = c.magasin.collection('patients');
    return [
      const OptionChamp(_titulaire, 'L’agent lui-même (titulaire)'),
      for (final m in svc.famille(agentId))
        if (svc.statutMembre(m, c.aujourdhui) == apMembreActif) OptionChamp('${m['id']}', '${patients.parId(m['patientId'])?['nom'] ?? ''} ${patients.parId(m['patientId'])?['prenom'] ?? ''} — ${apLibellesLiens['${m['lien']}']}'.trim()),
    ];
  }

  /// Les bénéficiaires proposés sont ceux de l'agent choisi : lui-même et ses ayants droit ACTIFS (un ayant droit expiré ou désactivé n'est pas proposé).
  void _choisirBeneficiaire(ContexteEcran c) {
    final ancien = _benef;
    _benef = ControleurFormulaire([
      ChampDef(nom: 'beneficiaire', libelle: 'Bénéficiaire', type: TypeChamp.select, col: ColChamp.plein, options: _agent.isEmpty ? const [OptionChamp(_titulaire, 'L’agent lui-même (titulaire)')] : _beneficiaires(c, _agent)),
    ], {'beneficiaire': _titulaire});
    _benef!.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => ancien?.dispose());
  }

  void _preparer(ContexteEcran c) {
    if (_ctl != null) return;
    final agents = _optionsAgents(c);
    final voulu = apAgentChoisi.value;
    _agent = agents.any((o) => o.valeur == voulu) ? voulu! : '';
    _ctl = ControleurFormulaire([
      ChampDef(nom: 'agent', libelle: 'Agent titulaire', type: TypeChamp.select, recherche: true, col: ColChamp.plein, options: [const OptionChamp('', '— Choisir un agent —'), ...agents]),
    ], {'agent': _agent});
    _ctl!.addListener(() {
      final a = '${_ctl!['agent'] ?? ''}';
      if (a != _agent) {
        _agent = a;
        apAgentChoisi.value = a.isEmpty ? null : a;
        _lignes.clear();
        _choisirBeneficiaire(c);
      }
      if (mounted) setState(() {});
    });
    _choisirBeneficiaire(c);
    _prestations = _svc(c).prestations(c.aujourdhui);
    _ligne = ControleurFormulaire([
      ChampDef(nom: 'prestation', libelle: 'Acte ou produit', type: TypeChamp.select, recherche: true, col: ColChamp.plein, options: [
        for (final p in _prestations) OptionChamp(p.cle, '${p.designation} — ${p.service.isEmpty ? '—' : p.service} — ${p.prixUnitaire == null ? 'à valoriser' : money(p.prixUnitaire)}${p.nature == apLigneProduit ? ' (PAMP)' : ''}'),
      ]),
      const ChampDef(nom: 'quantite', libelle: 'Quantité', type: TypeChamp.nombre),
    ], {'prestation': '', 'quantite': '1'});
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    _preparer(c);
    return ListenableBuilder(
        listenable: pilEcoute(c, [..._collections, 'produits']),
        builder: (context, _) {
          final svc = _svc(c);
          final registre = svc.bons.actives;
          return rhbEspace([
            Wrap(spacing: 8, runSpacing: 8, children: [
              BoutonSigh(key: const Key('m10ap:verifier'), libelle: 'Vérifier un bon', icone: LucideIcons.scanLine, variante: VarianteBouton.secondaire, onPressed: () => apOuvrirVerification(context, c)),
            ]),
            if (c.droit.editer) _emission(context, c, svc),
            TableauSigh(
              key: const Key('m10ap:registre'),
              titre: 'Registre des bons M10',
              lignes: registre,
              taillePage: 20,
              triInitial: 'date',
              sensInitial: 'desc',
              nomExport: 'assurance-personnel-bons',
              proposerImport: false,
              messageVide: 'Aucun bon de prise en charge émis.',
              rechercheExtra: (b) => '${b['numero']} ${b['agent']} ${b['matricule']} ${b['beneficiaire']}',
              filtres: [
                tbFiltrePeriode('date', () => c.aujourdhui),
                FiltreTableau(nom: 'lien', libelle: 'Lien', options: [for (final e in apLibellesLiens.entries) OptionChamp(e.key, e.value)]),
                FiltreTableau(nom: 'statutBon', libelle: 'Statut', options: [for (final e in apLibellesStatutsBon.entries) OptionChamp(e.key, e.value)]),
              ],
              colonnes: _colonnesBons,
              actionsLigne: (ctx, b) => [
                BoutonIcone(icone: LucideIcons.printer, libelle: 'Imprimer le ticket interne', onPressed: () => apImprimerBon(context, c, b)),
                BoutonIcone(icone: LucideIcons.fileDown, libelle: 'Télécharger le bon (PDF)', onPressed: () => apTelechargerBon(context, c, b)),
                if (c.droit.annuler && b['statutBon'] != apBonAnnule) BoutonIcone(icone: LucideIcons.ban, libelle: 'Annuler le bon', onPressed: () => _annuler(context, c, b)),
              ],
            ),
          ]);
        });
  }

  Widget _emission(BuildContext context, ContexteEcran c, AssurancePersonnelPoste svc) {
    final auj = c.aujourdhui;
    final a = _agent.isEmpty ? null : svc.agent(_agent);
    final benefId = '${_benef!['beneficiaire'] ?? _titulaire}';
    final membre = benefId == _titulaire ? null : svc.membres.parId(benefId);
    final patientId = membre == null ? '${svc.dossierDe(_agent)?['id'] ?? ''}' : '${membre['patientId']}';
    final reglages = svc.reglages(auj);
    final droits = a == null ? null : apDroitsA(svc.droitsDe(_agent), iso(auj), agent: '${a['nomComplet']}');
    final s = a == null ? null : apSituationPlafond(reglages: reglages, bons: svc.bons.actives, agentId: _agent, patientId: patientId, annee: auj.year);
    final valeur = _lignes.fold<double>(0, (x, l) => x + (l.prestation.prixUnitaire == null ? 0 : l.quantite * l.prestation.prixUnitaire!));
    return CarteSigh(
        titre: 'Émettre un bon de prise en charge',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: FormulaireSigh(controleur: _ctl!)),
            const SizedBox(width: 12),
            Expanded(child: FormulaireSigh(key: ValueKey('benef:$_agent'), controleur: _benef!)),
          ]),
          if (a != null && droits != null && s != null) ...[
            const SizedBox(height: 12),
            NoteSigh(
                droits.ouverts
                    ? 'Droits actifs — ${s.plafond == null ? 'prise en charge illimitée' : 'plafond ${money(s.plafond)} (${s.mode == apPlafondFoyer ? 'par foyer' : 'par bénéficiaire'}), consommé ${money(s.consomme)}, solde ${money(s.solde)}'}.'
                        '${patientId.isEmpty ? ' Aucun dossier patient lié : le lier à la fiche de l’agent.' : ''}'
                    : '${droits.refus!.code} : ${droits.refus!.motif} ${droits.refus!.geste}',
                key: const Key('m10ap:droits-solde'),
                ton: droits.ouverts && patientId.isNotEmpty ? TonSigh.succes : TonSigh.danger,
                icone: droits.ouverts ? LucideIcons.shieldCheck : LucideIcons.ban),
            if (droits.ouverts) ...[
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: FormulaireSigh(controleur: _ligne!)),
                const SizedBox(width: 8),
                BoutonSigh(key: const Key('m10ap:ajouter-ligne'), libelle: 'Ajouter', icone: LucideIcons.plus, variante: VarianteBouton.secondaire, onPressed: _ajouterLigne),
              ]),
              const SizedBox(height: 8),
              MiniTableauSigh(key: const Key('m10ap:lignes'), vide: 'Aucune ligne : ajouter un acte ou un produit.', colonnes: [
                ColonneMini('Prestation', (l) => '${l['designation']}'),
                ColonneMini('Service', (l) => '${l['service']}'),
                ColonneMini('Qté', (l) => '${l['quantite']}', droite: true),
                ColonneMini('Valeur statistique', (l) => '${l['valeur']}', droite: true),
                ColonneMini('', (l) => '', rendu: (l) => BoutonIcone(icone: LucideIcons.x, libelle: 'Retirer la ligne', onPressed: () => setState(() => _lignes.removeAt(l['i'] as int))))
              ], lignes: [
                for (final (i, l) in _lignes.indexed)
                  {
                    'i': i,
                    'designation': '${l.prestation.designation}${l.prestation.nature == apLigneProduit ? ' *' : ''}',
                    'service': l.prestation.service.isEmpty ? '—' : l.prestation.service,
                    'quantite': nombre(l.quantite),
                    'valeur': l.prestation.prixUnitaire == null ? 'à valoriser' : money(l.quantite * l.prestation.prixUnitaire!),
                  }
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: Text('Valeur statistique : ${money(valeur)} · Prise en charge clinique : 100 % · Net à payer : ${money(0)}',
                        key: const Key('m10ap:total'), style: rhbCorps)),
                BoutonSigh(key: const Key('m10ap:valider'), libelle: 'Valider le bon', icone: LucideIcons.badgeCheck, onPressed: _lignes.isEmpty ? null : () => _valider(context, c, membre)),
              ]),
            ],
          ],
        ]));
  }

  void _ajouterLigne() {
    final cle = '${_ligne!['prestation'] ?? ''}';
    final p = _prestations.where((x) => x.cle == cle).firstOrNull;
    final q = num.tryParse('${_ligne!['quantite'] ?? ''}'.replaceAll(',', '.'));
    if (p == null || q == null || q <= 0) {
      ToastsSigh.afficher(context, 'M10_BON_QUANTITE : choisir un acte ou un produit et une quantité strictement positive.', type: TypeToast.erreur);
      return;
    }
    setState(() => _lignes.add((prestation: p, quantite: q)));
    _ligne!.poser('prestation', '');
    _ligne!.poser('quantite', '1');
  }

  Future<void> _valider(BuildContext ctx, ContexteEcran c, Fiche? membre, {String? motifDerogation}) async {
    final svc = _svc(c);
    final r = svc.emettre(
        agentId: _agent,
        beneficiaire: membre,
        lignes: [..._lignes],
        date: c.aujourdhui,
        auteur: _auteur(c),
        motifDerogation: motifDerogation,
        peutDeroger: gestePeutEcran(c, gesteRhAssuranceDerogerPlafond));
    if (r.refus != null) {
      _refus(ctx, r.refus!);
      // M10-PLF-03 : le détenteur du geste réservé peut DÉROGER (horodaté, motivé) ; pour les autres la commande est absente.
      if (r.refus!.code == 'M10_PLF_03_DEPASSEMENT' && motifDerogation == null && gestePeutEcran(c, gesteRhAssuranceDerogerPlafond)) {
        final motif = await confirmerAvecMotif(ctx,
            titre: 'Déroger au plafond ?', message: '${r.refus!.motif} La dérogation est horodatée, signée de votre nom et journalisée.', libelleOk: 'Accorder la dérogation', dangereux: true);
        if (motif != null && ctx.mounted) await _valider(ctx, c, membre, motifDerogation: motif);
      }
      return;
    }
    final bon = r.bon!;
    setState(_lignes.clear);
    ToastsSigh.afficher(ctx, 'Bon ${bon['numero']} validé.', type: TypeToast.succes, detail: 'Bon interne non fiscalisé : aucune facture, aucune écriture, aucune créance.');
    apImprimerBon(ctx, c, bon);
  }

  Future<void> _annuler(BuildContext ctx, ContexteEcran c, Fiche bon) async {
    final motif = await confirmerAvecMotif(ctx,
        titre: 'Annuler le bon ${bon['numero']} ?', message: 'Le bon reste au registre, marqué « annulé » ; il ne compte plus à la consommation de l’agent.', libelleOk: 'Annuler le bon', dangereux: true);
    if (motif == null || !ctx.mounted) return;
    final r = _svc(c).annuler(bon, motif: motif, auteur: _auteur(c));
    if (r != null) return _refus(ctx, r);
    ToastsSigh.afficher(ctx, 'Bon ${bon['numero']} annulé.', type: TypeToast.succes);
  }
}
