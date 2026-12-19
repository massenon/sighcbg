import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_installation.dart';
import '../../core/service_parametres.dart';
import '../../donnees/config_emecef_poste.dart';
import '../../donnees/emecef_poste.dart';
import '../../donnees/facture_tiers_poste.dart' show transmettreFactureTiers;
import '../../donnees/journal_fiscal_poste.dart';
import '../../donnees/magasin.dart';
import '../../donnees/mecef_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m8/commun.dart' show modeDeFacture;
import 'commun.dart';
import 'lecture_fiscale.dart';

/// LES GESTES des écrans fiscaux (Direction, 06/12/2026) : la relance RÉELLE de la file, la fiche fiscale, la vérification du QR, l'inspection d'une transmission, le ticket d'un
/// avoir, le ticket de test du boîtier et l'aperçu du ticket. Aucun ne fabrique de code, de compteur ni de montant : chacun lit la pièce ou appelle le moteur.

String _t(Object? v) => '${v ?? ''}'.trim();

const TextStyle _mono = TextStyle(fontFamily: 'LiberationMono', fontSize: 12, color: JetonsShell.slate800);

/// Les groupes de taxe EN VIGUEUR sur ce poste : le groupe global des lignes et la correspondance catégorie → groupe (deux réglages datés du registre, jamais une constante).
({String global, Map<String, String> parCategorie}) groupesTaxeDuPoste(Magasin m, DateTime maintenant) {
  final service = serviceParametres(m, auteur: () => m.utilisateur, horloge: () => maintenant);
  final jour = parametreDateIso(maintenant);
  return (global: _t(service.valeur(mecefCleEmecefGroupeTaxe, jour)), parCategorie: mecefLireGroupesTaxeParCategorie(service.valeur(mecefCleEmecefGroupesTaxeParCategorie, jour)));
}

// --- la relance de la file -----------------------------------------------------------------------------------------------------------------

/// La FILE à relancer : les ventes de la caisse et les factures à une entreprise encore en attente de transmission.
List<Fiche> fileEnAttente(Magasin m) => [
      for (final f in normalisees(m))
        if (f['statutMecef'] == 'en_attente' && f['factureSimple'] != true) f,
      for (final f in m.collection(colFacturesTiers).actives)
        if (f['statutMecef'] == 'en_attente') {...f, 'patient': f['acheteurNom']},
    ];

/// Ce qui EMPÊCHE la relance avant tout envoi (aucun appareil configuré, compte e-MECeF incomplet) : un refus nommé, ou `null` quand la file peut partir.
RefusMecef? refusRelance(Magasin m, DateTime maintenant) {
  if (modeMecefDuPoste(m, maintenant) == 'emecef') return configEmecefDuPoste(m, maintenant).refus;
  return adaptateurDuPoste(m, maintenant).refus ??
      const RefusMecef('MECEF_EMISSION_NON_BRANCHEE', 'L’émission par le boîtier n’est pas branchée sur ce poste.', 'Les ventes restent des pro-forma.');
}

/// Le bilan d'une relance : ce qui a été envoyé, ce que le dispositif a certifié, ce qui a échoué (avec le dernier refus nommé).
class BilanRelance {
  int envoyees = 0;
  int certifiees = 0;
  int echecs = 0;
  String? dernierRefus;
}

/// RELANCE la file : chaque pièce en attente est RÉELLEMENT retransmise par le moteur (e-MECeF pour une vente de la caisse, la transmission des factures à une entreprise pour
/// les autres). Chaque tentative compte (`retransmissions`) et s'écrit au journal fiscal. [adaptateur] : un appareil d'essai (tests) ; absent, celui du poste.
Future<BilanRelance> relancerFile(Magasin m, List<Fiche> pieces,
    {required String role, required DateTime maintenant, DroitsGestes? gestes, AdaptateurMecefDgi? adaptateur}) async {
  final b = BilanRelance();
  final col = m.collection('factures');
  final dos = EtatEmecefPoste.dossier;
  final jeton = dos == null ? '' : ConfigEmecefPoste.jeton(dos);
  for (final f in pieces) {
    final id = '${f['id']}', numero = _t(f['numero'] ?? f['id']);
    if (f['type'] == typeFactureTiersPayeur) {
      final avant = journalFiscal(m).toutes.length;
      final r = await transmettreFactureTiers(m, id, role: role, maintenant: maintenant, fileul: ServiceInstallation.de(m).rattache, gestes: gestes);
      b.envoyees++;
      if (r.certifiee) {
        b.certifiees++;
      } else {
        b.echecs++;
        b.dernierRefus = r.refus == null ? null : '${r.refus!.code} : ${r.refus!.motif}';
      }
      // Le moteur écrit ses propres événements : la relance n'ajoute le sien que s'il n'a rien écrit pour cette pièce (jamais deux lignes pour un envoi).
      if (journalFiscal(m).toutes.length == avant) {
        journaliserEvenementFiscal(m,
            type: jfRetransmission, facture: numero, codeMecef: r.certifiee ? codeMecefDe(r.fiche ?? const {}) : null, resultat: r.certifiee ? 'certifiée' : (r.refus?.code ?? 'en attente'), detail: r.refus?.motif, jeton: jeton, maintenant: maintenant);
      }
      continue;
    }
    final refus = refusRetransmission(f, role, gestes: gestes);
    if (refus != null) {
      b.echecs++;
      b.dernierRefus = '${refus.code} : ${refus.motif}';
      continue;
    }
    col.mettreAJour(id, {'retransmissions': tentativesDe(f) + 1}, journaliser: false);
    final avant = journalFiscal(m).toutes.length;
    final r = await transmettreEmecef(m, id, maintenant: maintenant, adaptateur: adaptateur);
    if (r.ignore) {
      // Rien n'est parti (pièce hors du circuit) : la tentative n'est pas comptée.
      col.mettreAJour(id, {'retransmissions': tentativesDe(f)}, journaliser: false);
      continue;
    }
    b.envoyees++;
    if (r.ok) {
      b.certifiees++;
    } else {
      b.echecs++;
      b.dernierRefus = r.refus == null ? null : '${r.refus!.code} : ${epurerJeton(r.refus!.motif, jeton)}';
    }
    if (journalFiscal(m).toutes.length == avant) {
      journaliserEvenementFiscal(m,
          type: jfRetransmission, facture: numero, codeMecef: r.code, nim: r.nim, resultat: r.ok ? 'certifiée' : (r.refus?.code ?? 'en attente'), detail: r.refus?.motif, jeton: jeton, maintenant: maintenant);
    }
  }
  return b;
}

/// « Relancer tout » / « Synchroniser les en attente » : le refus préalable se nomme (rien n'est envoyé ni écrit) ; sinon la file part et le bilan se dit.
Future<void> relancerEnAttente(BuildContext context, ContexteEcran c, {VoidCallback? apres}) async {
  final mag = c.magasin;
  final file = fileEnAttente(mag);
  if (file.isEmpty) {
    ToastsSigh.afficher(context, 'Aucune facture en attente de transmission.');
    return;
  }
  final refus = refusRelance(mag, c.aujourdhui);
  if (refus != null) {
    ToastsSigh.afficher(context, '${refus.code} : ${refus.motif}', type: TypeToast.attention, detail: refus.geste, duree: const Duration(seconds: 9));
    return;
  }
  ToastsSigh.afficher(context, 'Relance de ${nombre(file.length)} pièce(s) en cours…', type: TypeToast.info);
  final b = await relancerFile(mag, file, role: c.role, maintenant: c.aujourdhui, gestes: gestesEcran(c));
  // Les avoirs en attente de certification partent avec la file (e-MECeF) : le moteur les envoie comme factures d'avoir.
  final avoirs = modeMecefDuPoste(mag, c.aujourdhui) == 'emecef' ? await transmettreAvoirsEnAttente(mag, maintenant: c.aujourdhui) : 0;
  apres?.call();
  if (!context.mounted) return;
  final details = [
    if (b.echecs > 0) '${nombre(b.echecs)} en échec${b.dernierRefus == null ? '' : ' — dernier refus : ${b.dernierRefus}'}',
    if (avoirs > 0) '${nombre(avoirs)} avoir(s) certifié(s)',
  ];
  ToastsSigh.afficher(context, '${nombre(b.certifiees)} pièce(s) certifiée(s) sur ${nombre(b.envoyees)} envoyée(s).',
      type: b.echecs == 0 ? TypeToast.succes : TypeToast.attention,
      detail: details.isEmpty ? null : details.join(' ; '),
      duree: const Duration(seconds: 9));
}

// --- la fiche fiscale, le QR, l'inspection --------------------------------------------------------------------------------------------------

/// Les deux montants que seul le dispositif rend : lus sur la pièce, sinon « non transmis ».
String htDgiTexte(Fiche f) => totauxDgiDe(f) == null ? libelleNonTransmis : money(totauxDgiDe(f)!.ht);
String tvaDgiTexte(Fiche f) => totauxDgiDe(f) == null ? libelleNonTransmis : money(totauxDgiDe(f)!.tva);

/// LA FICHE FISCALE d'une facture : ce que la pièce porte et ce que le dispositif a rendu. Le hors taxes et la TVA sont ceux de la réponse de la DGI, ou « non transmis ».
void afficherFicheFiscale(BuildContext ctx, Fiche f, {String groupeGlobal = '', Map<String, String> parCategorie = const {}}) {
  final c = ContexteEcran.of(ctx);
  final bases = basesParGroupe(f, groupeGlobal, parCategorie);
  final code = codeMecefDe(f);
  afficherTiroir<void>(ctx,
      titre: '${f['numero']}',
      sousTitre: 'Fiche fiscale — ${dateDe(f['date'])}',
      largeurMax: 672,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DescListeSigh([
          ('N° facture', '${f['numero']}'),
          ('Type', typeFiscalDe(f)),
          ('Code MECeF/DGI', code.isEmpty ? const BadgeSigh('Non attribué', ton: TonSigh.attention) : numeroMecefAffiche(f)),
          ('NIM', nimDe(f).isEmpty ? libelleNonTransmis : nimDe(f)),
          ('Compteurs', compteursDe(f).isEmpty ? libelleNonTransmis : compteursDe(f)),
          ('Heure DGI', heureDgiDe(f).isEmpty ? libelleNonTransmis : heureDgiDe(f)),
          ('Date d’émission', dateDe(f['date'])),
          ('Client', f['patient']),
          ('Dossier', f['patientCode']),
          ('Assureur', _t(f['assureur']).isEmpty ? 'Particulier' : _t(f['assureur'])),
          ('Nature', f['type']),
          ('Montant brut de la pièce', money(f['montantTTC'])),
          ('Chiffre d’affaires imputé', money(caDe(f))),
          for (final g in bases.keys.toList()..sort()) ('Base ${libelleGroupe(g)}', money(bases[g])),
          ('Hors taxes (réponse DGI)', htDgiTexte(f)),
          ('TVA (réponse DGI)', tvaDgiTexte(f)),
          ('Part assureur', money(f['partAssurance'])),
          ('Part assuré', money(f['partPatient'] ?? f['montantTTC'])),
          ('Mode de règlement', modeDeFacture(c.magasin, f)),
          ('Encaissé par', encaisseParDe(f).isEmpty ? '—' : encaisseParDe(f)),
          ('Statut fiscal', badgeStatut(f['statutMecef'])),
          ('Tentatives de retransmission', '${tentativesDe(f)}'),
          ('IFU émetteur', IdentiteClinique.ifu),
          ('RCCM', IdentiteClinique.rccm),
        ]),
        if (f['statutMecef'] == 'rejete') ...[
          const SizedBox(height: 16),
          NoteSigh(
              'Facture refusée${f['codeRetour'] != null ? ' (${f['codeRetour']})' : ''}${f['motifRefusMecef'] != null ? ' : ${f['motifRefusMecef']}' : ''}. Une correction puis une retransmission sont nécessaires avant archivage définitif.',
              ton: TonSigh.danger,
              icone: LucideIcons.fileX),
        ],
        if (f['statutMecef'] == 'a_verifier') ...[
          const SizedBox(height: 16),
          const NoteSigh('Réponse perdue : la vente a peut-être été émise. « Reprendre sans doubler » lit l’appareil et ne rejoue jamais l’émission.',
              ton: TonSigh.attention, icone: LucideIcons.circleHelp),
        ],
        if (f['statutMecef'] == 'expiree') ...[
          const SizedBox(height: 16),
          const NoteSigh('Facture expirée avant confirmation : la vente se renormalise.', ton: TonSigh.danger, icone: LucideIcons.clock),
        ],
      ]),
      pied: (_) => [BoutonSigh(libelle: 'Imprimer', icone: LucideIcons.printer, onPressed: () => imprimerFactureNormalisee(ctx, f))]);
}

/// « Vérifier le QR » : le contenu DÉCODÉ du QR code que le dispositif a rendu. Une pièce sans QR le dit : aucun contenu n'est reconstruit.
void verifierQrFiscal(BuildContext ctx, Fiche f) {
  final qr = qrDe(f);
  afficherModale<void>(ctx,
      titre: 'Vérifier le QR code',
      sousTitre: '${f['numero'] ?? f['reference'] ?? ''}',
      corps: qr.isEmpty
          ? const NoteSigh('Cette pièce ne garde aucun QR code rendu par le dispositif fiscal : elle n’est pas normalisée, ou sa normalisation n’a pas rendu de QR. Rien n’est reconstruit.',
              key: Key('mecef:qr-absent'), ton: TonSigh.attention, icone: LucideIcons.qrCode)
          : Column(key: const Key('mecef:qr-contenu'), crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              DescListeSigh([for (final (k, v) in decoderQrFiscal(qr)) (k, v)]),
              const SizedBox(height: 12),
              NoteSigh(
                  codeMecefDe(f).isNotEmpty && qr.contains(codeMecefDe(f))
                      ? 'Le QR code porte le code MECeF/DGI de la pièce.'
                      : 'Le code MECeF/DGI de la pièce ne figure pas dans ce QR code : à vérifier auprès de la DGI.',
                  ton: codeMecefDe(f).isNotEmpty && qr.contains(codeMecefDe(f)) ? TonSigh.succes : TonSigh.attention,
                  icone: LucideIcons.qrCode),
            ]),
      pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
}

/// Le texte JSON d'un objet, PASSÉ PAR `epurerJeton` : le jeton du compte n'apparaît jamais, ni un en-tête `Bearer`.
String jsonEpure(Object? o, String jeton) {
  String brut;
  try {
    brut = o is String ? o : const JsonEncoder.withIndent('  ').convert(o);
  } catch (_) {
    brut = '$o';
  }
  return epurerJeton(brut, jeton);
}

/// Ce que la pièce GARDE de la réponse du dispositif (rien n'est ajouté) : la réponse brute si le moteur l'a rangée, sinon les champs rendus.
Object? reponseRetenue(Fiche f) =>
    f['reponseMecef'] ??
    <String, Object?>{
      for (final e in <String, Object?>{
        'uid': f['uidMecef'],
        'codeMECeFDGI': f['codeMecefDgi'],
        'nim': f['nimMecef'],
        'counters': f['compteursMecef'],
        'dateTime': f['heureMecef'],
        'qrCode': f['qrCode'],
        'statutHttp': statutHttpDe(f).isEmpty ? null : statutHttpDe(f),
        'code': f['codeRetour'],
        'motif': f['motifRefusMecef'],
      }.entries)
        if (_t(e.value).isNotEmpty) e.key: e.value
    };

/// « Inspecter » : la demande et la réponse de la transmission d'une pièce, en JSON, le jeton RETIRÉ.
void inspecterTransmission(BuildContext ctx, Fiche f) {
  final dos = EtatEmecefPoste.dossier;
  final jeton = dos == null ? '' : ConfigEmecefPoste.jeton(dos);
  final requete = f['requeteMecef'];
  final reponse = reponseRetenue(f);
  Widget bloc(String titre, String texte, Key cle) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(titre, style: const TextStyle(color: JetonsShell.slate700, fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Container(
            key: cle,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: JetonsShell.slate50, border: Border.all(color: JetonsShell.slate200), borderRadius: BorderRadius.circular(8)),
            child: SelectableText(texte, style: _mono)),
      ]);
  afficherModale<void>(ctx,
      titre: 'Inspecter la transmission',
      sousTitre: '${f['numero']} — ${libelleEtatTransmission(etatTransmissionDe(f))}',
      taille: TailleModale.lg,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        DescListeSigh([
          ('Statut HTTP', statutHttpDe(f).isEmpty ? libelleNonTransmis : statutHttpDe(f)),
          ('Code de retour', _t(f['codeRetour']).isEmpty ? '—' : _t(f['codeRetour'])),
          ('NIM', nimDe(f).isEmpty ? libelleNonTransmis : nimDe(f)),
          ('Tentatives', '${tentativesDe(f)}'),
        ]),
        const SizedBox(height: 12),
        bloc('Demande', requete == null ? 'La demande envoyée n’est pas conservée sur cette pièce.' : jsonEpure(requete, jeton), const Key('mecef:inspecter:requete')),
        const SizedBox(height: 12),
        bloc('Réponse retenue sur la pièce', reponse is Map && reponse.isEmpty ? 'Aucune réponse du dispositif n’est retenue sur cette pièce.' : jsonEpure(reponse, jeton),
            const Key('mecef:inspecter:reponse')),
        const SizedBox(height: 12),
        const NoteSigh('Le jeton du compte e-MECeF n’est jamais affiché : il est retiré de tout texte avant l’affichage.', icone: LucideIcons.lock),
      ]),
      pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
}

// --- les tickets ---------------------------------------------------------------------------------------------------------------------------

/// L'avoir est-il réellement certifié ? Seulement s'il porte un code : sans code, l'écran ne dit jamais « transmis ».
bool avoirCertifie(Fiche a) => codeMecefDe(a).isNotEmpty && a['statutMecef'] == 'valide';

/// Le libellé de l'état fiscal d'un avoir : « Certifié » avec son code, sinon « En attente de certification » (ou le refus), jamais « transmis » sans code.
String etatAvoir(Fiche a) {
  if (avoirCertifie(a)) return 'Certifié';
  if (a['statutMecef'] == 'rejete') return 'Refusé';
  return 'Pro-forma';
}

/// La part de l'assureur ANNULÉE et la part de l'assuré REMBOURSÉE ou créditée par un avoir : celles que la fiche de l'avoir porte ; à défaut, la répartition de l'avoir au
/// prorata des parts de la facture d'origine (dite « au prorata » par l'écran).
({num assureur, num assure, bool prorata}) partsAvoir(Fiche a, Fiche? origine) {
  final montant = n(a['montant']);
  if (a['partAssureurAnnulee'] is num || a['partAssureAnnulee'] is num || a['partPatientRembourse'] is num) {
    final ass = n(a['partAssureurAnnulee']);
    return (assureur: ass, assure: a['partPatientRembourse'] is num ? n(a['partPatientRembourse']) : (a['partAssureAnnulee'] is num ? n(a['partAssureAnnulee']) : montant - ass), prorata: false);
  }
  final total = n(origine?['montantTTC']);
  if (origine == null || total <= 0 || n(origine['partAssurance']) <= 0) return (assureur: 0, assure: montant, prorata: false);
  final ass = arrondiJs(montant * n(origine['partAssurance']) / total);
  return (assureur: ass, assure: montant - ass, prorata: true);
}

/// LE TICKET 80 mm D'UN AVOIR : la pièce d'avoir, la facture d'origine et son code MECeF/DGI en désignation, le bloc fiscal seulement si l'avoir est certifié.
EntreeTicket ticketAvoir(ContexteEcran c, Fiche a) {
  final ag = acteur(c);
  final origine = a['factureId'] == null ? null : c.magasin.collection('factures').parId(a['factureId']);
  final codeOrigine = origine == null ? '' : codeMecefDe(origine);
  final parts = partsAvoir(a, origine);
  final montant = n(a['montant']);
  return EntreeTicket(
    operateur: ag.nom,
    fonctionOperateur: ag.fonction,
    numeroOperateur: ag.matricule,
    numero: '${a['reference'] ?? a['id']}',
    typeVente: 'AVOIR',
    patient: _t(a['patient']).isEmpty ? null : _t(a['patient']),
    assureur: _t(origine?['assureur']).isEmpty ? null : _t(origine?['assureur']),
    dossier: _t(a['patientCode']).isEmpty ? null : _t(a['patientCode']),
    date: DateTime.tryParse('${a['horodatage'] ?? a['date'] ?? ''}') ?? c.aujourdhui,
    lignes: [
      LigneArticle(
          designation: 'AVOIR SUR FACTURE ${a['factureNumero'] ?? ''}${codeOrigine.isEmpty ? '' : ' — CODE D’ORIGINE $codeOrigine'}${_t(a['motif']).isEmpty ? '' : ' — ${_t(a['motif'])}'}',
          quantite: 1,
          prixUnitaire: montant,
          montant: montant),
    ],
    total: montant,
    partAssureur: parts.assureur,
    partPatient: parts.assure,
    mecef: avoirCertifie(a) && nimDe(a).isNotEmpty
        ? BlocMecef(nim: nimDe(a), code: codeMecefDe(a), compteurs: compteursDe(a).isEmpty ? null : compteursDe(a), heure: heureDgiDe(a).isEmpty ? null : heureDgiDe(a), qr: qrDe(a).isEmpty ? null : qrDe(a))
        : null,
  );
}

void _journaliserTicketAvoir(Magasin m, Fiche a, String sortie) =>
    m.journaliser('Édition du ticket d’avoir', 'MECEF', 'Ticket d’avoir', '${a['reference'] ?? a['id']}', null, {'sortie': sortie});

/// « Ticket de l’avoir » : l'aperçu du rouleau 80 mm, d'où il s'imprime et se télécharge ; chaque sortie est journalisée.
Future<void> imprimerTicketAvoir(BuildContext ctx, Fiche a) {
  final c = ContexteEcran.of(ctx);
  return afficherApercuTicket(ctx, ticketAvoir(c, a), '${a['reference'] ?? a['id']}', apresEdition: (sortie) => _journaliserTicketAvoir(c.magasin, a, sortie));
}

/// « Télécharger le ticket de l’avoir (PDF) ».
Future<void> telechargerTicketAvoir(BuildContext ctx, Fiche a) async {
  final c = ContexteEcran.of(ctx);
  final chemin = await telechargerTicketPdf(ctx, ticketAvoir(c, a), '${a['reference'] ?? a['id']}');
  if (chemin != null) _journaliserTicketAvoir(c.magasin, a, 'pdf');
}

/// Un ticket FICTIF, sans aucune valeur fiscale : [mention] le dit sur chaque zone libre du rouleau (type de vente, numéro, patient, désignations). Aucun bloc fiscal, aucun code,
/// aucun compteur : rien de ce qu'il imprime ne peut passer pour une pièce.
EntreeTicket ticketFictif(ContexteEcran c, String mention) {
  final ag = acteur(c);
  return EntreeTicket(
    operateur: ag.nom,
    fonctionOperateur: ag.fonction,
    numeroOperateur: ag.matricule,
    numero: mention,
    typeVente: mention,
    patient: mention,
    date: c.aujourdhui,
    lignes: [
      LigneArticle(designation: mention, quantite: 1, prixUnitaire: 0, montant: 0),
      LigneArticle(designation: 'LIGNE D’ESSAI — $mention', quantite: 1, prixUnitaire: 0, montant: 0),
    ],
    total: 0,
    partPatient: 0,
  );
}

/// « Imprimer un ticket de test » : un ticket NON FISCAL (aucun appel au dispositif), marqué « TEST — SANS VALEUR FISCALE » ; chaque sortie est journalisée.
Future<void> imprimerTicketTest(BuildContext ctx) {
  final c = ContexteEcran.of(ctx);
  return afficherApercuTicket(ctx, ticketFictif(c, mentionTicketTest), mentionTicketTest,
      apresEdition: (sortie) => c.magasin.journaliser(actionTicketTest, 'MECEF', entiteTicketTest, mentionTicketTest, null, {'sortie': sortie}));
}

/// « Prévisualiser le ticket » : le ticket tel que l'identité et l'imprimante en vigueur l'impriment, sur des lignes fictives marquées « EXEMPLE ».
Future<void> previsualiserTicket(BuildContext ctx) => afficherApercuTicket(ctx, ticketFictif(ContexteEcran.of(ctx), mentionTicketExemple), mentionTicketExemple);

// --- les sorties ---------------------------------------------------------------------------------------------------------------------------

/// Ouvre la fenêtre d'export du kit sur des lignes déjà arrêtées par l'écran (rapport mensuel, livre des ventes).
Future<void> exporterLignes(BuildContext ctx, {required String nom, required String titre, required List<ColonneTableau> colonnes, required List<Fiche> lignes}) => ouvrirExport(
    ctx,
    SourceExport(nom: nom, titre: titre, colonnes: () => colonnes, lignes: (_) => lignes, nbSelection: 0, nbFiltre: lignes.length, nbTout: lignes.length, filtreActif: false));

/// Imprime (aperçu, puis PDF) un tableau de lignes arrêtées par l'écran. Geste réservé du kit : refusé, il se dit ; chaque sortie est journalisée (jamais le contenu).
Future<void> imprimerLignes(BuildContext ctx,
    {required String titre, required List<ColonneTableau> colonnes, required List<Fiche> lignes, List<(String, String)> filtres = const []}) async {
  final c = ContexteEcran.capturer(ctx);
  Map<String, Object?> detail({RefusExport? refus}) => detailJournalExport(
      portee: PorteeExport.toutAvecFiltre, lignes: lignes.length, filtreActif: filtres.isNotEmpty, colonnes: colonnes.length, mode: 'tableau', refus: refus, identifiants: const []);
  if (!peutImprimerTableau(c)) {
    ToastsSigh.afficher(ctx, 'Impression refusée : votre profil n’a pas le droit d’imprimer depuis ce tableau.',
        type: TypeToast.erreur, detail: 'Le droit se règle par rôle (Rôles et permissions › Gestes réservés).');
    journaliserSortie(c, action: actionJournalImpression, reference: titre, succes: false, detail: detail(refus: const RefusExport('IMPRESSION_RESERVEE', 'droit retiré', '')));
    return;
  }
  final maintenant = c?.aujourdhui ?? DateTime.now();
  journaliserSortie(c, action: actionJournalImpression, reference: titre, detail: detail());
  await afficherApercu(
      ctx,
      PieceA4(
        titre: titre,
        reference: PieceA4.reference_(maintenant, ImpressionPoste.prochainNumero()),
        utilisateur: c == null || c.agent.nom.isEmpty ? 'Utilisateur' : c.agent.nom,
        edite: maintenant,
        filtres: filtres.isEmpty ? const [('Filtre', 'aucun')] : filtres,
        blocs: [
          BlocTableau(TableauEtat(colonnes: [
            for (final col in colonnes) ColonneEtat(libelle: col.libelle, valeur: (r) => col.enTexte(r), droite: col.droite),
          ], lignes: lignes)),
        ],
      ));
}
