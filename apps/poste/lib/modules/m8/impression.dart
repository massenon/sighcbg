import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart'
    show EntreeTicket, IdentiteImprimee, ReferentielEmcf, cleAxeNonRenseigne, colTypesVersement, colVersements, versementsDeFacture, libelleDeType, iso, parametreDateIso;

import '../../core/service_parametres.dart';
import '../../donnees/emecef_poste.dart' show configEmecefDuPoste;
import '../../donnees/lecture_factures_poste.dart' show lecteurFactures;
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/identite_poste.dart';
import '../../impression/piece.dart';
import '../../kit/acteur.dart';
import '../../shell/contexte_ecran.dart';
import '../mecef/commun.dart' show entreeTicketDeFacture;
import 'commun.dart';

String _ref(ContexteEcran c) =>
    PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero());

/// L'EN-TÊTE D'UNE PIÈCE DE CAISSE EST CELUI DE SA DATE (`P.etat({date: f.date})`, Direction 06/11/2026) : une facture d'hier garde l'identité d'hier.
IdentiteImprimee _identite(ContexteEcran c, Fiche f) => identiteImprimeeDe(c.magasin, datePiece(f, c.aujourdhui));

/// Aperçu de la facture (ou pro-forma) : la pièce est établie à l'instant de l'impression, par l'agent connecté (RG-12).
Future<void> imprimerFacture(BuildContext ctx, Fiche f,
        {bool proforma = false, Fiche? jumelle}) =>
    afficherApercu(ctx, pieceFactureDe(ctx, f, proforma: proforma, jumelle: jumelle));

/// La pièce de la facture, telle qu'[imprimerFacture] l'imprime (extraite pour « Imprimer la sélection », une facture par page : même pièce, même en-tête de sa date).
PieceA4 pieceFactureDe(BuildContext ctx, Fiche f, {bool proforma = false, Fiche? jumelle}) {
  final c = ContexteEcran.of(ctx);
  return pieceFacture(f,
      proforma: proforma,
      // MECeF fermé (bascule P0-5) : la pièce imprimée ne porte pas le bloc fiscal ; l'en-tête légal (IFU, RCCM) reste.
      mecefActif: mecefEnService(c.magasin),
      jumelle: jumelle,
      utilisateur: acteur(c).nom,
      // « OPERATEUR : » du modèle de facture (10/12/2026) : le matricule puis le nom de l'agent qui édite ; l'ASSUREUR est nommé (la pièce ne porte que son code).
      operateur: [acteur(c).matricule, acteur(c).nom].where((x) => x.trim().isNotEmpty).join(' - '),
      nomAssureur: nomAssureurDe(c.magasin, f),
      edite: c.aujourdhui,
      reference: _ref(c),
      identite: _identite(c, f));
}

/// Le NOM de la compagnie d'une pièce (la fiche ne porte que son code) ; `null` quand il n'est pas lisible.
String? nomAssureurDe(Magasin m, Fiche f) {
  if (f['assureur'] == null) return null;
  for (final x in m.collection('assureurs').toutes) {
    if ('${x['code']}' == '${f['assureur']}' && '${x['nom'] ?? ''}'.trim().isNotEmpty) return '${x['nom']}';
  }
  return null;
}

Future<void> imprimerRecu(BuildContext ctx, Fiche f, {Fiche? versement}) => afficherApercu(ctx, pieceRecuDe(ctx, f, versement: versement));

/// Le reçu de caisse d'une facture, tel qu'[imprimerRecu] l'imprime (extrait pour « Imprimer la sélection », un reçu par page).
PieceA4 pieceRecuDe(BuildContext ctx, Fiche f, {Fiche? versement}) {
  final c = ContexteEcran.of(ctx);
  final types = c.magasin.collection(colTypesVersement).toutes;
  return pieceRecu(f,
      versement: versement,
      // Le reçu DÉTAILLÉ liste chaque versement en vigueur (mode, modalité, référence, montant) ; une pièce d'avant les versements en porte un implicite (son mode unique).
      versements: versementsDeFacture(f, c.magasin.collection(colVersements).toutes),
      libelleType: (code) => libelleDeType(types, code, repli: modeLabel),
      utilisateur: acteur(c).nom, edite: c.aujourdhui, reference: _ref(c), identite: _identite(c, f));
}

Future<void> imprimerEngagement(BuildContext ctx, Fiche f) {
  final c = ContexteEcran.of(ctx);
  return afficherApercu(
      ctx,
      pieceEngagement(f,
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          reference: _ref(c),
          joursEntreTranches: seuilClinique(c.magasin, 'caisse.pasEcheancierReliquatJours', c.aujourdhui),
          identite: _identite(c, f)));
}

// --- le ticket de caisse d'une facture ÉMISE : imprimable et téléchargeable à tout moment (Direction, 06/12/2026) ------------------------------------------------------

/// Ce que le journal d'audit note à chaque édition d'un ticket depuis le registre (RG-12) : l'action et l'entité.
const String actionEditionTicket = 'Édition du ticket de caisse';
const String entiteEditionTicket = 'Ticket de caisse';

/// Le ticket que l'on s'apprête à éditer est-il une RÉÉDITION ? Oui dès qu'une édition de ce ticket est déjà au journal, ou que la pièce n'est pas du jour (son
/// original a été remis à la caisse le jour de l'émission). Le ticket porte alors « DUPLICATA » : une pièce émise se reproduit, elle ne se réécrit jamais.
bool ticketEstDuplicata(Magasin m, Fiche f, DateTime aujourdhui) {
  final numero = '${f['numero'] ?? f['id']}';
  if (m.collection('audit').toutes.any((a) => a['action'] == actionEditionTicket && '${a['reference']}' == numero && a['succes'] != false)) return true;
  final jour = '${f['date'] ?? ''}';
  return jour.length >= 10 && jour.substring(0, 10) != iso(aujourdhui);
}

/// Le ticket 80 mm de la facture, tel que le modèle de la clinique le veut : l'opérateur est l'agent connecté (numéro - nom), l'assureur est nommé, le bloc fiscal
/// n'existe que pour une pièce réellement normalisée.
EntreeTicket ticketDeFacture(ContexteEcran c, Fiche f) {
  final a = acteur(c);
  String? nomAssureur;
  if (f['assureur'] != null) {
    for (final x in c.magasin.collection('assureurs').toutes) {
      if ('${x['code']}' == '${f['assureur']}' && '${x['nom'] ?? ''}'.trim().isNotEmpty) nomAssureur = '${x['nom']}';
    }
  }
  final mg = c.magasin;
  final jour = datePiece(f, c.aujourdhui);
  final fiscal = mecefEnService(mg);
  // Les libellés des groupes de taxe : ceux du référentiel fiscal en vigueur à la date de la pièce (jamais écrits ici).
  final libelles = <String, String>{};
  if (fiscal) {
    try {
      for (final g in ReferentielEmcf.enVigueur(mg.collection('referentielsEmcf').actives, parametreDateIso(jour))?.groupesTaxe ?? const []) {
        if (g.libelle.trim().isNotEmpty) libelles[g.code] = g.libelle.trim();
      }
    } catch (_) {
      // Sans référentiel lisible, le récapitulatif imprime le groupe seul.
    }
  }
  final services = [for (final s in lecteurFactures(mg).servicesDeFacture(f)) if (s != cleAxeNonRenseigne) s];
  final mode = modeDeFacture(mg, f);
  return entreeTicketDeFacture(f,
      service: services.isEmpty ? null : services.join(', '),
      modeReglement: mode == '—' ? null : mode,
      parente: f['factureParenteId'] == null ? null : mg.collection('factures').parId(f['factureParenteId']),
      libellesGroupesTaxe: libelles,
      operateur: a.nom,
      fonctionOperateur: a.fonction,
      numeroOperateur: a.matricule,
      nomAssureur: nomAssureur,
      groupeTaxe: fiscal ? configEmecefDuPoste(mg, jour).groupeTaxe : '',
      duplicata: ticketEstDuplicata(c.magasin, f, c.aujourdhui),
      // Tant que le MECeF n'est pas actif, la facture émise est une PRO-FORMA (règle du 10/12/2026).
      mecefEnService: fiscal);
}

void _journaliserTicket(Magasin m, Fiche f, String sortie, bool duplicata) =>
    m.journaliser(actionEditionTicket, 'M8', entiteEditionTicket, '${f['numero'] ?? f['id']}', null, {'sortie': sortie, 'duplicata': duplicata});

/// « Imprimer le ticket » : l'aperçu du rouleau, d'où le ticket s'imprime et se télécharge, autant de fois que voulu. Chaque sortie est journalisée.
Future<void> imprimerTicketFacture(BuildContext ctx, Fiche f) {
  final c = ContexteEcran.of(ctx);
  final m = c.magasin;
  final t = ticketDeFacture(c, f);
  return afficherApercuTicket(ctx, t, '${f['numero'] ?? f['id']}', apresEdition: (sortie) => _journaliserTicket(m, f, sortie, t.duplicata));
}

/// « Télécharger le ticket (PDF) » : sans aperçu, par la fenêtre « Enregistrer sous » ouverte sur « Téléchargements ». Rend le chemin écrit, ou `null`.
Future<String?> telechargerTicketFacture(BuildContext ctx, Fiche f) async {
  final c = ContexteEcran.of(ctx);
  final m = c.magasin;
  final t = ticketDeFacture(c, f);
  final chemin = await telechargerTicketPdf(ctx, t, '${f['numero'] ?? f['id']}');
  if (chemin != null) _journaliserTicket(m, f, 'pdf', t.duplicata);
  return chemin;
}
