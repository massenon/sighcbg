import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/identite_poste.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m8/commun.dart' show n, m, dateDe, lignesDe, contenuQrFiscal;

export '../m8/commun.dart' show n, m, dateDe, lignesDe;

/// Le référentiel fiscal de la maquette (`D.PARAM_FISCAL`), tel que le poste l'embarque — le RÉGIME choisi y reste ; le taux du régime NORMAL est le paramètre daté
/// `taux_fiscaux.tvaTauxNormal` EN VIGUEUR à [date] (absente : l'horloge du poste), complément du lot 1 de l'inventaire des valeurs en dur.
ParamFiscal paramFiscal(Magasin mag, [DateTime? date]) =>
    ParamFiscal.depuis((mag.referentiels['paramFiscal'] as Map).cast()).aLaDate(mag.collection(parCollectionParametres).toutes, date ?? mag.horloge());

/// Les factures NORMALISÉES : tout sauf les pro-forma. La maquette les filtre aussi par exercice (sélecteur de l'en-tête M12) : ce sélecteur n'est
/// pas encore porté, le registre montre donc tous les exercices — limite dite dans le plan.
List<Fiche> normalisees(Magasin mag) => [
      for (final f in mag.collection('factures').actives)
        if (f['proforma'] != true) f
    ];

/// Les CINQ ÉTATS d'une pièce du registre fiscal (E2299) : ceux du domaine. Toute vente est normalisée, il n'y a pas de « facture simple ». Les
/// identifiants STOCKÉS `valide` et `rejete` restent ceux des jeux du poste.
const statutsMecef = {
  'valide': ('Normalisée', TonSigh.succes),
  'en_attente': ('En attente de transmission', TonSigh.attention),
  'a_verifier': ('À vérifier', TonSigh.attention),
  'rejete': ('Refusée', TonSigh.danger),
  'expiree': ('Expirée', TonSigh.danger),
  // Une pièce JAMAIS normalisée puis annulée (Direction, 06/12/2026) : hors registre, jamais « Refusée » (réservé à un refus de la DGI).
  'sans_objet': ('Sans objet', TonSigh.neutre),
};

/// Les options de filtre du statut fiscal : les cinq états, par identifiant stocké.
List<OptionChamp> get optionsStatutMecef =>
    [for (final e in etatsMecef) OptionChamp(e.stocke, e.libelle)];

Widget badgeStatut(Object? s) {
  final x = statutsMecef['$s'];
  return BadgeSigh(x?.$1 ?? '—', ton: x?.$2 ?? TonSigh.neutre);
}

Widget _mono(String t, {double taille = 12, Color? couleur, FontWeight? poids}) =>
    Text(t,
        style: TextStyle(
            fontFamily: 'LiberationMono',
            fontSize: taille,
            color: couleur ?? JetonsShell.slate900,
            fontWeight: poids));

ColonneTableau colFacture() => ColonneTableau(
    cle: 'numero',
    libelle: 'N° facture',
    sansCoupure: true,
    texte: (f) => '${f['numero']}',
    rendu: (_, f) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _mono('${f['numero']}',
                  couleur: JetonsShell.navy800, poids: FontWeight.w600),
              f['numeroMecef'] != null
                  ? _mono(numeroMecefAffiche(f),
                      taille: 10, couleur: JetonsShell.slate400)
                  : const Text('Non transmise',
                      style: TextStyle(
                          color: JetonsShell.warning600, fontSize: 10)),
            ]));

ColonneTableau colDate() => ColonneTableau(
    cle: 'date',
    libelle: 'Date',
    sansCoupure: true,
    texte: (f) => dateDe(f['date']));

ColonneTableau colMontantTtc() => ColonneTableau(
    cle: 'montantTTC',
    libelle: 'Montant TTC',
    droite: true,
    texte: (f) => m(f['montantTTC']),
    rendu: (_, f) => Text(m(f['montantTTC']),
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)));

ColonneTableau colTva(ParamFiscal p) => ColonneTableau(
    cle: 'tva',
    libelle: 'TVA',
    droite: true,
    valeur: (f) => tvaRegistre(n(f['montantTTC']), p),
    texte: (f) => m(tvaRegistre(n(f['montantTTC']), p)));

ColonneTableau colStatut() => ColonneTableau(
    cle: 'statutMecef',
    libelle: 'Statut fiscal',
    texte: (f) => statutsMecef['${f['statutMecef']}']?.$1 ?? '—',
    rendu: (_, f) => badgeStatut(f['statutMecef']));

/// Le contenu du code QR fiscal d'une facture normalisée : le QR renvoyé par le dispositif quand la fiche le porte, sinon sa forme
/// `F;IFU émetteur;code MECeF/DGI;IFU client (13 zéros s'il est inconnu);date et heure AAAAMMJJHHMMSS`.
String _contenuQrFiscal(Fiche f, String code, String ifuEmetteur, Fiche? patient) => contenuQrFiscal(f, code, ifuEmetteur, ifuClientDe(f, patient));

String _heureDe(Object? date) {
  final d = DateTime.tryParse('${date ?? ''}');
  return d == null ? '' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// La facture normalisée imprimée, d'après la facture SoBAPS n° 26FNA00026 : lignes HT/TTC, taxes, totaux, montant en lettres, bloc de certification.
PieceA4 pieceFactureNormalisee(Fiche f, ParamFiscal p,
    {Fiche? patient,
    required String utilisateur,
    required DateTime edite,
    required String reference,
    IdentiteImprimee? identite}) {
  // La facture de la caisse est celle d'un PATIENT : normalisée sans acheteur ni AIB, net à payer = TTC (Direction de Baguidi, 16/11/2026, E3772).
  final fn = factureNormalisee(f, p, facturePatient: true);
  final i = identite ?? IdentiteImprimee.semence;
  // Tant que la pièce n'est pas certifiée par le boîtier ou l'e-MECeF, elle est une PRO-FORMA, titre compris (règle du 10/12/2026). Ce registre n'existe que module ouvert.
  final proForma = factureImprimeeProForma(f, mecefEnService: true);
  return PieceA4(
    identite: identite,
    titre: proForma ? titreFactureProForma : 'Facture de vente — normalisée',
    filigrane: proForma ? 'Pro-forma' : null,
    sousTitre: '${f['numero']}${f['numeroMecef'] != null ? ' — ${numeroMecefAffiche(f)}' : ''}',
    reference: reference,
    utilisateur: utilisateur,
    edite: edite,
    cartouche: [
      ('Facture n°', '${f['numero']}'),
      ('Date', dateDe(f['date'])),
      ('Client', '${f['patient'] ?? ''}'),
      ('Dossier client', '${f['patientCode'] ?? ''}'),
      // E14 (corrigé le 31/10/2026) : l'« IFU client » est celui du CLIENT, vide s'il est inconnu, jamais celui de la clinique.
      ('IFU client', ifuClientDe(f, patient)),
      ('Nature', '${f['type'] ?? ''}'),
    ],
    blocs: [
      BlocTableau(fn.lignes),
      BlocTableau(fn.taxes),
      if (fn.mentionExoneration != null)
        BlocTexte(fn.mentionExoneration!, italique: true),
      BlocTableau(fn.totaux),
      const BlocTexte(mecefMentionFacturePatient, italique: true),
      const BlocTexte('Devise : FCFA'),
      BlocTexte('${p.mentionMontant} :', gras: true),
      BlocTexte(fn.enLettres.toUpperCase(), gras: true),
      // Le bloc fiscal (QR, NIM, code, compteurs) ne s'imprime QUE sur une pièce réellement normalisée ; sinon le bandeau DEMO, jamais un faux code (E2299).
      if (fn.blocFiscal) ...[
        BlocCadreFiscal(
            titre: 'Facture normalisée MECeF',
            lignes: ['NIM-TC : ${fn.nim}', 'Code MECeF : ${fn.codeDgi}', 'Compteurs : ${fn.compteurs}'],
            qr: _contenuQrFiscal(f, fn.codeDgi, i.ifu, patient),
            contenuQr: 'Contenu du code QR fiscal : ${_contenuQrFiscal(f, fn.codeDgi, i.ifu, patient)}',
            pied: 'Normalisée le ${dateDe(f['date'])} ${_heureDe(f['date'])}',
            echantillon: numeroMecefDeDemonstration(f)),
      ] else ...[
        for (final l in fn.bandeau) BlocTexte(l, gras: l == fn.bandeau.first),
        // Le paragraphe « FACTURE PRO-FORMA : ce document n’est pas une facture normalisée (…) » n'est plus imprimé (utilisateur, 11/12/2026) : le bandeau DEMO suffit.
      ],
      if (!proForma)
        const BlocTexte(
            'Facture normalisée émise conformément au dispositif de facturation électronique en vigueur en République du Bénin. Toute facture non revêtue du code MECeF/DGI et du code à barres de vérification est réputée non conforme.',
            italique: true),
    ],
    signatures: const [
      Signature('Mention du caissier', mention: 'Signature et cachet'),
      Signature('Visa et cachet de la Direction'),
    ],
  );
}

Future<void> imprimerFactureNormalisee(BuildContext ctx, Fiche f) {
  final c = ContexteEcran.of(ctx);
  return afficherApercu(
      ctx,
      pieceFactureNormalisee(f, paramFiscal(c.magasin),
          patient: c.magasin.collection('patients').parId(f['patientId']),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          reference: PieceA4.reference_(
              c.aujourdhui, ImpressionPoste.prochainNumero()),
          // La facture normalisée imprime l'identité en force À SA DATE (Direction, 06/11/2026).
          identite: identiteImprimeeDe(c.magasin, datePiece(f, c.aujourdhui))));
}


/// Le TICKET 80 mm d'une facture ÉMISE (imprimante de caisse) : les montants de la pièce et, pour une pièce réellement NORMALISÉE par l'API e-MECeF, le bloc fiscal rendu par la DGI à la
/// confirmation (NIM, code MECeF/DGI, compteurs, heure ; le QR code est celui de la pièce, `qrCode`). Une pièce non normalisée n'imprime aucun bloc fiscal : rien n'est fabriqué.
///
/// Le modèle du ticket de la clinique (06/12/2026) : [numeroOperateur] précède le nom de l'opérateur ; [nomAssureur] est le NOM de la compagnie (la fiche ne porte que son
/// code) ; [groupeTaxe] est le groupe de taxe transmis au dispositif, imprimé sur les lignes d'une pièce réellement normalisée seulement ; [duplicata] marque une réédition.
EntreeTicket entreeTicketDeFacture(Fiche f,
    {required String operateur,
    String? fonctionOperateur,
    String? numeroTicket,
    String? numeroOperateur,
    String? nomAssureur,
    String groupeTaxe = '',
    bool duplicata = false,
    String? service,
    String? modeReglement,
    Fiche? parente,
    Map<String, String> libellesGroupesTaxe = const {},
    bool mecefEnService = true}) {
  final fiscal = mecefBlocTicketDeFiche(f);
  // TANT QUE LE MECeF N'EST PAS ACTIF, LA FACTURE ÉMISE EST UNE PRO-FORMA (règle du 10/12/2026) : le ticket le dit dans son titre.
  final proForma = factureImprimeeProForma(f, mecefEnService: mecefEnService);
  final lignes = [
    for (final l in lignesDe(f).where((l) => l['designation'] != null))
      LigneArticle(
          designation: '${l['designation']}'.toUpperCase(),
          quantite: n(l['quantite']),
          // Une ligne qui porte une part de REMISE GLOBALE (Direction, 08/12/2026) s'imprime pour son montant net, celui que la normalisation a reçu.
          // La remise CONVENTIONNELLE (VD-03) réduit aussi le montant net de la ligne : même lecture.
          prixUnitaire: n(l['remiseGlobale']) + n(l[champRemiseConventionnelle]) > 0 && n(l['quantite']) > 0 ? n(l['montant']) / n(l['quantite']) : n(l['prixNet'] ?? l['prixUnitaire']),
          montant: n(l['remiseGlobale']) + n(l[champRemiseConventionnelle]) > 0 ? n(l['montant']) : n(l['quantite']) * n(l['prixNet'] ?? l['prixUnitaire']),
          // Le groupe de taxe de la ligne quand elle le porte, sinon celui transmis au dispositif ; jamais sur une pièce non normalisée.
          groupeTaxe: fiscal == null ? '' : ('${l['groupeTaxe'] ?? ''}'.trim().isEmpty ? groupeTaxe : '${l['groupeTaxe']}'.trim()),
          mention: l['exclu'] == true ? mentionExcluCouverture : '')
  ];
  final date = DateTime.tryParse('${f['date'] ?? ''}') ?? DateTime.now();
  return EntreeTicket(
    operateur: operateur,
    fonctionOperateur: fonctionOperateur,
    numeroOperateur: numeroOperateur,
    duplicata: duplicata,
    service: service,
    modeReglement: modeReglement,
    bonPriseEnCharge: '${f['bonPriseEnCharge'] ?? ''}'.trim().isEmpty ? null : '${f['bonPriseEnCharge']}',
    // Double assurance : la facture de rang 2 affiche le numéro et le code MECeF/DGI de sa parente (données figées de la réponse de la DGI, jamais recalculées).
    factureParente: f['factureParenteId'] == null && f['factureParenteNumero'] == null ? null : '${parente?['numero'] ?? f['factureParenteNumero'] ?? ''}',
    codeMecefParente: parente == null ? null : mecefBlocTicketDeFiche(parente)?.code,
    libellesGroupesTaxe: libellesGroupesTaxe,
    patient: '${f['patient'] ?? ''}'.trim().isEmpty ? null : '${f['patient']}',
    numero: numeroTicket ?? '${f['numero']}',
    typeVente: f['assureur'] != null ? 'ASSURANCE' : 'COMPTANT',
    assureur: f['assureur'] == null ? null : ((nomAssureur ?? '').trim().isEmpty ? '${f['assureur']}' : nomAssureur!.trim()),
    dossier: '${f['patientCode'] ?? ''}'.isEmpty ? null : '${f['patientCode']}',
    date: date,
    lignes: lignes,
    total: n(f['montantTTC']),
    // La remise accordée (Direction, 08/12/2026) : le ticket dit le brut et la remise ; sans remise, rien.
    remise: n(f['montantRemises']) > 0 ? n(f['montantRemises']) : null,
    partAssureur: n(f['partAssurance']),
    partPatient: n(f['partPatient'] ?? f['montantTTC']),
    regle: n(f['montantPaye']),
    mecef: fiscal == null ? null : BlocMecef(nim: fiscal.nim, code: fiscal.code, compteurs: fiscal.compteurs.isEmpty ? null : fiscal.compteurs, heure: fiscal.heure.isEmpty ? null : fiscal.heure, qr: '${f['qrCode'] ?? ''}'.trim().isEmpty ? null : '${f['qrCode']}'),
    baseMecef: fiscal == null ? null : n(f['baseMecef']),
    proforma: proForma,
    mentionProForma: proForma && f['proforma'] != true ? mentionCourteProForma(f, mecefEnService: mecefEnService) : null,
  );
}
