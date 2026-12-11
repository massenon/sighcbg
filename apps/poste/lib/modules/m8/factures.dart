import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/lecture_factures_poste.dart';
import '../../donnees/normalisation_mecef.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import '../pil/pil_filtres_stats.dart' show pilChampChoix;
import 'commun.dart';
import 'filtres_caisse.dart';
import 'impression.dart';
import 'paiements.dart' show ouvrirEncaissementFacture;

num _n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
String _m(Object? v) => money(v, avecDevise: false);
String _date(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '' : dateFR(d);
}

/// Colonnes partagées par les écrans de facturation (`colNumero`, `colPatientF`, … de m8-facturation.js).
final colNumero = ColonneTableau(
  cle: 'numero',
  libelle: 'N° facture',
  sansCoupure: true,
  rendu: (_, f) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${f['numero']}',
            style: const TextStyle(
                fontFamily: 'LiberationMono',
                color: JetonsShell.navy800,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w600)),
        if (f['numeroMecef'] != null)
          Text(numeroMecefAffiche(f),
              style: const TextStyle(
                  fontFamily: 'LiberationMono',
                  color: JetonsShell.slate400,
                  fontSize: 10,
                  height: 15 / 10)),
      ]),
  texte: (f) => '${f['numero'] ?? ''}',
);

final colPatient = ColonneTableau(
  cle: 'patient',
  libelle: 'Patient',
  rendu: (_, f) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${f['patient'] ?? ''}',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                color: JetonsShell.slate800,
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w500)),
        Text('${f['patientCode'] ?? ''}',
            style: const TextStyle(
                fontFamily: 'LiberationMono',
                color: JetonsShell.slate400,
                fontSize: 12,
                height: 16 / 12)),
      ]),
  texte: (f) => '${f['patient'] ?? ''} ${f['patientCode'] ?? ''}',
);

final colDate = ColonneTableau(
    cle: 'date',
    libelle: 'Date',
    sansCoupure: true,
    texte: (f) => _date(f['date']),
    valeur: (f) => f['date'],
    valeurExport: (f) => valeurExportDate(f['date']));

final colMontant = ColonneTableau(
  cle: 'montantTTC',
  libelle: 'Montant',
  droite: true,
  texte: (f) => _m(f['montantTTC']),
  valeurExport: (f) => valeurExportNombre(f['montantTTC']),
  rendu: (_, f) => Text(_m(f['montantTTC']),
      style: const TextStyle(
          color: JetonsShell.slate700,
          fontSize: 14,
          height: 20 / 14,
          fontWeight: FontWeight.w600,
          fontFeatures: [FontFeature.tabularFigures()])),
);

final colReliquat = ColonneTableau(
  cle: 'reliquat',
  libelle: 'Reste dû',
  droite: true,
  texte: (f) => _m(f['reliquat']),
  valeurExport: (f) => valeurExportNombre(f['reliquat']),
  rendu: (_, f) => _n(f['reliquat']) > 0
      ? Text(_m(f['reliquat']),
          style: const TextStyle(
              color: JetonsShell.danger600,
              fontSize: 14,
              height: 20 / 14,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()]))
      : const Text('—',
          style: TextStyle(
              color: JetonsShell.slate400, fontSize: 12, height: 16 / 12)),
);

final colStatutPaiement = ColonneTableau(
    cle: 'statutPaiement',
    libelle: 'Règlement',
    rendu: (_, f) => statutBadge(f['statutPaiement']),
    texte: (f) =>
        '${statutsMetier['${f['statutPaiement']}']?.$1 ?? f['statutPaiement'] ?? ''}');

Widget _badgeMecef(Object? s) {
  const m = {
    'valide': ('Validée', TonSigh.succes),
    'en_attente': ('En attente', TonSigh.attention),
    'rejete': ('Rejetée', TonSigh.danger),
    // Jamais normalisée puis annulée (Direction, 06/12/2026) : « Rejetée » est réservé à un refus de la DGI.
    'sans_objet': ('Sans objet', TonSigh.neutre)
  };
  final x = m['$s'] ?? ('—', TonSigh.neutre);
  return BadgeSigh(x.$1, ton: x.$2);
}

/// Le libellé d'une valeur d'axe : « Non renseigné » pour ce qui ne se déduit pas (jamais deviné).
String libelleAxeFacture(String v) => v == cleAxeNonRenseigne ? libelleAxeNonRenseigne : v;

String _libelleDe(List<(String, String)> paires, String code) {
  for (final p in paires) {
    if (p.$1 == code) return p.$2;
  }
  return tbLibelleCode(code);
}

String libelleTypeVente(String code) => code == typeVenteAssurance ? 'Assurance' : 'Comptant';
String libelleStatutReglementFacture(Fiche f) => _libelleDe(statutsReglementFacture, statutReglementDeFacture(f));
String libelleStatutFiscalFacture(Fiche f) => _libelleDe(statutsFiscauxFacture, statutFiscalDeFacture(f));

/// Détail d'une facture (`detailFacture`) : deux KPI, puis la fiche. Avec le [lecteur] du registre, la fiche dit aussi le type de vente, le statut fiscal, le ou les
/// services des lignes et le ou les caissiers qui ont encaissé (« Non renseigné » quand rien ne le dit).
Widget detailFacture(Fiche f, {LecteurFactures? lecteur}) {
  final reste = _n(f['reliquat']);
  final assure = f['assureur'] != null;
  final caissiers = lecteur?.caissiersDeFacture(f) ?? const <String>[];
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    KpiGrilleSigh(colonnes: 2, kpis: [
      KpiSigh(
          libelle: 'Montant total',
          valeur: money(f['montantTTC']),
          icone: LucideIcons.receipt),
      KpiSigh(
          libelle: 'Reste à payer',
          valeur: money(f['reliquat']),
          icone: LucideIcons.wallet,
          ton: reste > 0 ? TonSigh.danger : TonSigh.succes),
    ]),
    const SizedBox(height: 16),
    DescListeSigh([
      (
        'N° facture',
        Text('${f['numero']}',
            style: const TextStyle(
                fontFamily: 'LiberationMono',
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: JetonsShell.slate800))
      ),
      (
        'N° MECeF',
        f['numeroMecef'] != null
            ? Text(numeroMecefAffiche(f),
                style: const TextStyle(
                    fontFamily: 'LiberationMono',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: JetonsShell.slate800))
            : const BadgeSigh('Non transmise', ton: TonSigh.attention)
      ),
      ('Date', _date(f['date'])),
      ('Patient', f['patient']),
      (
        'Dossier',
        Text('${f['patientCode'] ?? '—'}',
            style: const TextStyle(
                fontFamily: 'LiberationMono',
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: JetonsShell.slate800))
      ),
      ('Nature', f['type']),
      if (lecteur != null) ...[
        ('Type de vente', libelleTypeVente(typeVenteDeFacture(f))),
        ('Statut fiscal', libelleStatutFiscalFacture(f)),
        ('Service', lecteur.servicesDeFacture(f).isEmpty ? libelleAxeNonRenseigne : lecteur.servicesDeFacture(f).map(libelleAxeFacture).join(', ')),
      ],
      ('Montant HT', money(f['montantHT'])),
      ('Montant TTC', '${money(f['montantTTC'])}${mentionAValoriser(f)}'),
      (
        'Part assurance',
        assure
            ? '${money(f['partAssurance'])} (${f['tauxPriseEnCharge']} %)'
            : 'Sans objet'
      ),
      ('Part patient', '${money(f['partPatient'])}${mentionAValoriser(f)}'),
      ('Montant réglé', money(f['montantPaye'])),
      ('Mode de règlement', modeLabel(f['modePaiement'])),
      if (lecteur != null) ('Encaissé par', caissiers.isEmpty ? '—' : caissiers.map(libelleAxeFacture).join(', ')),
      ('Statut', statutBadge(f['statutPaiement'])),
    ]),
  ]);
}

/// Les deux commandes du TICKET DE CAISSE d'une facture émise (Direction, 06/12/2026) : « Imprimer le ticket » et « Télécharger le ticket (PDF) », à tout moment et
/// autant de fois que voulu (une réédition porte « DUPLICATA »). En boutons (pied de fiche) ou en icônes (ligne de tableau).
List<Widget> commandesTicketFacture(BuildContext ctx, Fiche f, {bool icones = false}) => icones
    ? [
        BoutonIcone(icone: LucideIcons.receiptText, libelle: 'Imprimer le ticket', onPressed: () => imprimerTicketFacture(ctx, f)),
        BoutonIcone(icone: LucideIcons.fileDown, libelle: 'Télécharger le ticket (PDF)', onPressed: () => telechargerTicketFacture(ctx, f)),
      ]
    : [
        BoutonSigh(
            key: const Key('facture:ticket-imprimer'),
            libelle: 'Imprimer le ticket',
            icone: LucideIcons.receiptText,
            variante: VarianteBouton.secondaire,
            onPressed: () => imprimerTicketFacture(ctx, f)),
        BoutonSigh(
            key: const Key('facture:ticket-telecharger'),
            libelle: 'Télécharger le ticket (PDF)',
            icone: LucideIcons.fileDown,
            variante: VarianteBouton.secondaire,
            onPressed: () => telechargerTicketFacture(ctx, f)),
      ];

/// « NORMALISER » une facture PRO-FORMA depuis sa fiche (décision de l'utilisateur, 10/12/2026) : la pièce part au MECeF par la retransmission existante
/// (`normaliserFactureProForma`). La commande est ABSENTE quand le MECeF n'est pas en service, quand la pièce n'est pas une pro-forma à normaliser, ou sans le droit d'écrire
/// de l'écran ; le geste réservé `mecef_retransmettre` est contrôlé au clic et son refus se nomme (code, motif, geste). Tracé au journal (RG-12).
List<Widget> commandeNormaliserFacture(BuildContext ctx, Fiche f, {VoidCallback? apres}) {
  final c = ContexteEcran.of(ctx);
  if (!c.droit.editer || !commandeNormaliserPossible(f, mecefEnService: mecefEnService(c.magasin))) return const [];
  return [
    BoutonSigh(
        key: const Key('facture:normaliser'),
        libelle: 'Normaliser',
        icone: LucideIcons.send,
        onPressed: () {
          final r = normaliserFactureProForma(c.magasin, '${f['id']}', role: c.role, gestes: gestesEcran(c), maintenant: c.aujourdhui);
          if (r.ok) {
            ToastsSigh.afficher(ctx, 'Facture normalisée : ${f['numero']} (${r.numero}).',
                type: TypeToast.succes, detail: 'Même numéro de facture ; sa réimpression est la facture normalisée.', annuler: r.annuler);
          } else if (r.code == 'MECEF_TRANSMISSION_EN_COURS') {
            ToastsSigh.afficher(ctx, 'Transmission au MECeF en cours : ${f['numero']}.', type: TypeToast.info, detail: r.motif, duree: const Duration(seconds: 6));
          } else if (!r.ignore) {
            ToastsSigh.afficher(ctx, 'Normalisation non aboutie (${r.code}) : la facture ${f['numero']} reste une pro-forma.',
                type: TypeToast.attention, detail: '${r.motif} ${r.geste}', duree: const Duration(seconds: 12));
          }
          apres?.call();
        }),
  ];
}

/// Les colonnes « de lecture » du registre, masquées à l'ouverture : l'agent les affiche par le menu « Colonnes », l'export les écrit alors.
const colonnesFactureMasquees = ['typeVente', 'modes', 'encaisseur', 'service'];

List<ColonneTableau> colonnesLectureFacture(Magasin mg, LecteurFactures lecteur) => [
      ColonneTableau(cle: 'typeVente', libelle: 'Type de vente', texte: (f) => libelleTypeVente(typeVenteDeFacture(f))),
      ColonneTableau(cle: 'modes', libelle: 'Mode de règlement', texte: (f) => modeDeFacture(mg, f)),
      ColonneTableau(cle: 'encaisseur', libelle: 'Encaissé par', texte: (f) => lecteur.caissiersDeFacture(f).map(libelleAxeFacture).join(', ')),
      ColonneTableau(cle: 'service', libelle: 'Service', texte: (f) => lecteur.servicesDeFacture(f).map(libelleAxeFacture).join(', ')),
    ];

/// Les AXES du filtre avancé du registre des factures (Direction, 06/12/2026), lus sur le registre : le patient, la compagnie ou « Particulier », le type de vente, le
/// statut du règlement, le statut fiscal, le mode de règlement, le caissier, le service, le type de prestation. Un axe sans valeur n'est pas offert.
List<ChampDef?> axesFiltreFactures(Magasin mg, List<Fiche> factures, LecteurFactures lecteur, {bool compagnie = true, bool typeVente = true}) {
  final assureurs = mg.collection('assureurs').toutes;
  String nomAssureur(String code) {
    if (code == filtreParticulier) return 'Particulier (sans assurance)';
    for (final a in assureurs) {
      if ('${a['code']}' == code) return '${a['nom'] ?? code}';
    }
    return code;
  }

  final compagnies = tbDistincts(factures, 'assureur').toList();
  return [
    tbTexte('patient', 'Patient (nom ou dossier)'),
    if (compagnie)
      tbChoix('assureur', 'Compagnie / particulier', 'Toutes les compagnies et les particuliers', [if (factures.any((f) => f['assureur'] == null)) filtreParticulier, ...compagnies],
          etiquette: nomAssureur),
    if (typeVente) pilChampChoix('typeVente', 'Type de vente', 'Comptant et assurance', const [typeVenteComptant, typeVenteAssurance], etiquette: libelleTypeVente),
    pilChampChoix('statut', 'Statut du règlement', 'Tous les statuts', [for (final s in statutsReglementFacture) s.$1], etiquette: (v) => _libelleDe(statutsReglementFacture, v)),
    pilChampChoix('fiscal', 'Statut fiscal', 'Tous les statuts fiscaux', [for (final s in statutsFiscauxFacture) s.$1], etiquette: (v) => _libelleDe(statutsFiscauxFacture, v)),
    () {
      final modes = typesParMode(mg, factures);
      return modes.isEmpty ? null : pilChampChoix('mode', 'Mode de règlement', 'Tous les modes', [for (final x in modes) x.$1], etiquette: (v) => modes.firstWhere((x) => x.$1 == v).$2);
    }(),
    tbChoix('encaisseur', 'Encaissé par', 'Tous les agents de caisse', [for (final f in factures) ...lecteur.caissiersDeFacture(f)], etiquette: libelleAxeFacture),
    tbChoix('service', 'Service', 'Tous les services', [for (final f in factures) ...lecteur.servicesDeFacture(f)], etiquette: libelleAxeFacture),
    tbChoix('prestation', 'Type de prestation', 'Toutes les prestations', [for (final f in factures) ...prestationsDeFacture(f)], etiquette: (v) {
      final l = libelleCategorieLigne(v);
      return l == v ? tbLibelleCode(v) : l;
    }),
  ];
}

/// Le filtre du domaine tel que le bandeau le pose.
FiltreFactures filtreFacturesDe(FiltreTb fl, {String? assureur}) => FiltreFactures(
    du: fl.du,
    au: fl.au,
    patient: fl['patient'],
    assureur: assureur ?? fl['assureur'],
    typeVente: fl['typeVente'],
    statut: fl['statut'],
    fiscal: fl['fiscal'],
    mode: fl['mode'],
    caissier: fl['encaisseur'],
    service: fl['service'],
    prestation: fl['prestation']);

/// Les indicateurs RECALCULÉS sur les factures retenues : le nombre, le chiffre d'affaires (imputé), l'encaissé, le reste (les quatre cartes, Direction, 07/12/2026).
List<KpiSigh> kpisFactures(List<Fiche> rows) {
  final t = totauxFactures(rows);
  return [
    KpiSigh(libelle: 'Factures', valeur: nombre(t.nombre), icone: LucideIcons.receipt),
    KpiSigh(libelle: 'Chiffre d’affaires', valeur: money(chiffreAffairesImpute(rows)), icone: LucideIcons.trendingUp, ton: TonSigh.info),
    KpiSigh(libelle: 'Encaissé', valeur: money(t.encaisse), icone: LucideIcons.banknote, ton: TonSigh.succes),
    KpiSigh(libelle: 'Reste à recouvrer', valeur: money(t.reste), icone: LucideIcons.handCoins, ton: TonSigh.attention),
  ];
}

/// Le montant total des pièces retenues et ses deux parts : la ligne de synthèse sous les quatre cartes (rien n'est retiré du calcul).
List<(String, String)> syntheseFactures(List<Fiche> rows) {
  final t = totauxFactures(rows);
  return [('Montant total', money(t.montantTotal)), ('Part assureur', money(t.partAssureur)), ('Part assuré', money(t.partAssure))];
}

/// `m8-factures` — « Factures » : consultation du registre des factures émises. Une facture s'établit depuis l'écran d'émission.
///
/// FILTRES AVANCÉS ET EXPORT (Direction, 06/12/2026), par le bandeau des tableaux de bord : la période (du jour aux dates libres) et les axes de [axesFiltreFactures] se
/// COMBINENT ; les indicateurs sont recalculés sur ce qui reste ; « Exporter » du bandeau sort les totaux et les filtres en force, l'export du tableau (CSV, Excel) sort les
/// factures retenues. Le ticket de caisse s'imprime et se télécharge depuis la ligne et depuis la fiche.
class EcranFactures extends StatelessWidget with EcranMaquette {
  const EcranFactures({super.key});

  @override
  String get description =>
      'Ensemble des factures émises, avec suivi du règlement, de la prise en charge assurance et de la transmission MECeF.';

  @override
  String get regle =>
      'Cet écran consulte les factures émises. Une facture s’établit depuis l’écran d’émission, seul endroit où se choisissent les prestations et la répartition assureur / patient : le bouton « Nouveau » y conduit plutôt que d’ouvrir une saisie incomplète. Les filtres se combinent et les totaux suivent ce qui est filtré. Le service d’une ligne et le caissier d’un règlement ancien sont déduits des référentiels ; ce qui ne se déduit pas est dit « Non renseigné ».';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      BoutonSigh(
          libelle: 'Avoirs',
          icone: LucideIcons.fileMinus,
          variante: VarianteBouton.secondaire,
          onPressed: () => c.aller('m8-remboursements')),
      if (c.droit.editer)
        BoutonSigh(
            libelle: 'Nouvelle facture',
            icone: LucideIcons.plus,
            onPressed: () => c.aller('m8-facturation')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mg = c.magasin;
    final col = mg.collection('factures');
    return FiltresTableauBord(
      nom: 'factures',
      titre: 'Factures',
      ecoute: Listenable.merge([col, mg.collection(colVersements)]),
      // La fourchette de montant (Direction, 08/12/2026) complète les axes du registre ; elle borne le montant total de la pièce.
      axes: (c) => [...axesFiltreFactures(mg, col.toutes, lecteurFactures(mg)), ...axesMontantCaisse()],
      construire: (context, fl, sortie) {
        final lecteur = lecteurFactures(mg);
        final filtre = filtreFacturesDe(fl);
        final retenues = [for (final f in lecteur.filtrer(col.actives, filtre)) if (dansFourchetteMontant(fl, f['montantTTC'])) f];
        final kpis = sortie.kpis(kpisFactures(retenues));
        final synthese = syntheseFactures(retenues);
        for (final e in synthese) {
          sortie.ligne('Indicateur', e.$1, e.$2);
        }
        return CrudSigh(
          collection: col,
          entite: 'facture',
          entiteP: 'factures',
          creerVers: 'm8-facturation',
          triInitial: 'date',
          sensInitial: 'desc',
          taillePage: 15,
          filtre: (f) => lecteur.retient(f, filtre) && dansFourchetteMontant(fl, f['montantTTC']),
          colonnesMasquees: colonnesFactureMasquees,
          colonnes: [
            colNumero,
            colDate,
            colPatient,
            ColonneTableau(
                cle: 'type',
                libelle: 'Nature',
                rendu: (_, f) => BadgeSigh('${f['type'] ?? ''}', ton: TonSigh.navy),
                texte: (f) => '${f['type'] ?? ''}'),
            colMontant,
            ColonneTableau(
              cle: 'partAssurance',
              libelle: 'Part assurance',
              droite: true,
              texte: (f) => f['assureur'] != null ? _m(f['partAssurance']) : '',
              rendu: (_, f) => f['assureur'] != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                          Text(_m(f['partAssurance']),
                              style: const TextStyle(
                                  color: JetonsShell.slate700,
                                  fontSize: 14,
                                  height: 20 / 14)),
                          Text('${f['assureur']} ${f['tauxPriseEnCharge']} %',
                              style: const TextStyle(
                                  color: JetonsShell.slate400,
                                  fontSize: 12,
                                  height: 16 / 12)),
                        ])
                  : const Text('—',
                      style: TextStyle(
                          color: JetonsShell.slate400,
                          fontSize: 12,
                          height: 16 / 12)),
            ),
            ColonneTableau(
                cle: 'montantPaye',
                libelle: 'Réglé',
                droite: true,
                texte: (f) => _m(f['montantPaye'])),
            colReliquat,
            colStatutPaiement,
            ColonneTableau(
                cle: 'statutMecef',
                libelle: 'MECeF',
                rendu: (_, f) => _badgeMecef(f['statutMecef']),
                texte: (f) => '${f['statutMecef'] ?? ''}'),
            ...colonnesLectureFacture(mg, lecteur),
          ],
          // Les filtres rapides du tableau : ce que le bandeau ne porte pas (la nature de la pièce, l'état détaillé de la transmission).
          filtres: [
            FiltreTableau(
                nom: 'type',
                libelle: 'Nature',
                options: [for (final n in naturesFactureListe) OptionChamp(n)]),
            FiltreTableau(nom: 'statutMecef', libelle: 'MECeF', options: [
              OptionChamp('valide', 'Validée'),
              OptionChamp('en_attente', 'En attente'),
              OptionChamp('rejete', 'Rejetée')
            ]),
          ],
          kpis: (_) => kpis,
          synthese: (_) => synthese,
          detail: (f) => detailFacture(f, lecteur: lecteur),
          etat: (ctx, f) => imprimerFacture(ctx, f),
          // Le ticket de caisse : imprimable et téléchargeable depuis la ligne et depuis la fiche, à tout moment.
          actionsLigneSup: (ctx, f) => commandesTicketFacture(ctx, f, icones: true),
          // « Encaisser » au pied de la fiche (utilisateur, 11/12/2026) : une pièce qui porte un reste à payer s'encaisse d'ici, par la fenêtre de la caisse (session, prix à
          // valoriser et versements contrôlés par elle). Absent sans droit d'écriture ou sur une pièce soldée.
          piedDetailSup: (ctx, f) => [
            if (c.droit.editer && _n(f['reliquat']) > 0 && f['proforma'] != true)
              BoutonSigh(key: Key('factures:encaisser:${f['id']}'), libelle: 'Encaisser', icone: LucideIcons.coins, onPressed: () {
                Navigator.of(ctx, rootNavigator: true).pop();
                ouvrirEncaissementFacture(ctx, f);
              }),
            ...commandeNormaliserFacture(ctx, f),
            ...commandesTicketFacture(ctx, f)
          ],
          // « Imprimer la sélection » : la facture COMPLÈTE de chaque ligne cochée, une par page (la même pièce qu'« Imprimer »).
          documentLigne: (ctx, f) => pieceFactureDe(ctx, f),
          titreDetail: (f) => '${f['numero']}',
          sousTitreDetail: (f) => '${f['patient'] ?? ''}',
        );
      },
    );
  }
}
