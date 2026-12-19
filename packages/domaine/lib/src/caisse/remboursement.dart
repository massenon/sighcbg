/// REMBOURSEMENTS & ANNULATIONS : port de la modale « Nouvelle opération » de `m8-remboursements` (prototype_html/assets/js/modules/m8-facturation.js).
///
/// Trois natures, trois effets, tous motivés et journalisés (RG-12) :
///   · « Remboursement »  : rend un trop-perçu, la facture n'est pas touchée ;
///   · « Facture avoir »  : APPELLE le moteur unique `emettreAvoir` (collection `avoirs`), plafond cumulé, ligne nommée, contre-passation en brouillon ;
///   · « Annulation »     : la facture repasse impayée, marquée annulée (elle n'est jamais supprimée, RG-14). Une facture NORMALISÉE ne s'annule que par un AVOIR MECeF
///                          (Direction, 06/12/2026) : le moteur unique `emettreAvoir` l'émet pour tout ce qui reste de la pièce, son statut fiscal n'est jamais basculé.
///
/// Décision de la Direction du 31/10/2026 (B10), corrigée dans la maquette PUIS portée : UN SEUL canal d'avoir (E12). La nature « Facture avoir »
/// n'écrit plus une pièce NÉGATIVE dans `factures` ; l'opération garde le lien (`avoirId`, `avoirNumero`). Un montant est strictement supérieur
/// à 0 FCFA (E10). Rejoué sur les vecteurs de `test/vecteurs/remboursements.json`, engendrés en pilotant la modale réelle.
///
/// Corrigé dans la maquette PUIS porté (E8) : la référence `RB-NNNNN` est lue sur les opérations existantes, plus un compteur de page.
/// E11 CORRIGÉ le 06/12/2026 (décision « Normalisation MECeF ») : l'annulation d'une facture normalisée ÉMET l'avoir MECeF (pièce `avoirs`, `statutMecef: en_attente`,
/// transmise comme facture d'avoir par le poste, qui reçoit son propre code) ; la facture reste « normalisée » (immuable). Seule une pièce JAMAIS normalisée passe encore
/// son statut MECeF à « rejeté » (comportement de la maquette, vecteurs inchangés).
library;

import '../format/js.dart';
import 'avoir.dart';
import 'prise_en_charge_personnel.dart' show montantImputeDeLaPiece;
import '../mecef/etats.dart' show porteBlocFiscal;
import '../numerotation/numerotation.dart';

class RefusOperation implements Exception {
  const RefusOperation(this.motif);
  final String motif;
  @override
  String toString() => motif;
}

class OperationEnregistree {
  const OperationEnregistree(
      {required this.remboursement, this.avoir, this.patchFacture});

  /// La fiche `remboursements` à insérer (porte `avoirId` et `avoirNumero` pour la nature « Facture avoir »).
  final Map<String, Object?> remboursement;

  /// L'avoir émis par le moteur unique (nature « Facture avoir », et « Annulation » d'une facture NORMALISÉE) : fiche `avoirs`, contre-passation, nouveau cumul de la facture.
  final AvoirEmis? avoir;

  /// Ce qu'il faut écrire sur la facture d'origine (nature « Annulation » seulement).
  final Map<String, Object?>? patchFacture;
}

const naturesOperation = ['Facture avoir', 'Remboursement', 'Annulation'];

/// Le refus nommé de l'annulation d'une facture normalisée dont les avoirs couvrent déjà tout le montant.
const String codeAnnulationDejaContrepassee = 'ANNULATION_DEJA_CONTREPASSEE';

/// Le motif du moteur d'avoir pour chaque « cas de figure » du formulaire (les motifs de `m8-facture-avoir`).
const motifsMoteurAvoir = {
  'erreur': 'Erreur de facturation',
  'non_rendu': 'Prestation non réalisée',
  'remboursement': 'Autre (préciser en observations)',
  'annulation': 'Prestation non réalisée',
};

/// Les factures proposées : réglées en tout ou partie, les plus récentes d'abord, 200 au plus.
List<Map<String, Object?>> facturesConcernables(
    List<Map<String, Object?>> factures) {
  final l = factures
      .where((f) =>
          nombreOuZero(f['montantPaye']) > 0 || f['statutPaiement'] != 'impayee')
      .toList()
    ..sort((a, b) => '${b['date'] ?? ''}'.compareTo('${a['date'] ?? ''}'));
  return l.take(200).toList();
}

String _ref(Iterable<Map<String, Object?>> fiches) => numeroSuivant('caisse.remboursements', existants: fiches);

/// `Enregistrer`. [saisie] : `factureId, nature, motifAvoir, refacturation, date, montant, motif, autorisePar` (valeurs du formulaire).
/// Pour la nature « Facture avoir », [avoirs] / [facturesMere] / [idAvoir] / [jour] / [utilisateur] alimentent le moteur unique `emettreAvoir`.
/// Lève [RefusOperation] : champ manquant, montant non strictement positif, ou refus NOMMÉ du moteur d'avoir (plafond cumulé, mère consolidée).
///
/// [mecefActif] : l'état du module MECEF, lu par l'appelant dans les fermetures en vigueur et passé en paramètre (PRD Baguidi, P0-5). Module fermé,
/// l'avoir né ici ne pose pas `statutMecef` et l'annulation ne passe plus la facture en MECeF « rejeté » : aucune notification de rejet ne naît.
OperationEnregistree enregistrerOperation({
  required Map<String, Object?> saisie,
  required Map<String, Object?>? facture,
  required List<Map<String, Object?>> remboursements,
  List<Map<String, Object?>> avoirs = const [],
  List<Map<String, Object?>> facturesMere = const [],
  String idAvoir = 'AVR-NOUVEAU',
  String jour = '',
  String utilisateur = '',
  String? horodatage,
  bool mecefActif = true,
  String compteCreance = '411000',
}) {
  bool vide(String k) => '${saisie[k] ?? ''}'.trim().isEmpty;
  if (['factureId', 'nature', 'date', 'montant', 'motif', 'autorisePar']
      .any(vide)) {
    throw const RefusOperation('Le formulaire comporte des erreurs.');
  }
  final montant = nombreOuZero(saisie['montant']);
  // E10 (corrigé dans la maquette le 31/10/2026) : une opération de 0 FCFA ne corrige rien.
  if (!(montant > 0)) {
    throw const RefusOperation(
        'Le montant doit être strictement supérieur à 0 FCFA.');
  }
  final v = <String, Object?>{
    ...saisie,
    'montant': montant,
    if (facture != null) ...{
      'factureNumero': facture['numero'],
      'patient': facture['patient'],
      'patientCode': facture['patientCode'],
    },
    'reference': _ref(remboursements),
  };
  final nature = '${saisie['nature']}';
  AvoirEmis? avoir;
  Map<String, Object?>? patch;
  if (nature == 'Facture avoir') {
    if (facture == null) {
      throw const RefusOperation('Choisir la facture concernée.');
    }
    // B10 : UN SEUL canal. Le moteur écrit l'avoir (collection `avoirs`) ; l'opération garde le lien.
    final motifMoteur = motifsMoteurAvoir['${saisie['motifAvoir']}'] ??
        'Autre (préciser en observations)';
    final motif = '${saisie['motif'] ?? ''}';
    try {
      avoir = emettreAvoir(
        facture: facture,
        idAvoir: idAvoir,
        lignes: [
          {
            'designation':
                'Avoir sur facture ${facture['numero']} : ${motif.isEmpty ? motifMoteur : motif}',
            'montant': montant,
          }
        ],
        motif: motifMoteur,
        observations: motif,
        // Un client libre n'a pas de crédit patient (RL-CL-09) : son avoir est toujours un remboursement direct en caisse.
        remboursement:
            '${saisie['motifAvoir']}' == 'remboursement' || facture['clientLibre'] == true ? 'especes' : 'creance',
        date: '${saisie['date']}',
        origine: 'caisse',
        horodatage: horodatage,
        jour: jour.isEmpty ? '${saisie['date']}' : jour,
        utilisateur: utilisateur,
        mecefActif: mecefActif,
        facturesMere: facturesMere,
        avoirs: avoirs,
        compteCreance: compteCreance,
      );
    } on RefusAvoir catch (r) {
      throw RefusOperation(r.motif);
    }
    v['avoirId'] = idAvoir;
    v['avoirNumero'] = avoir.avoir['reference'];
  } else if (nature == 'Annulation' && facture != null) {
    // UNE FACTURE NORMALISÉE NE S'ANNULE QUE PAR UN AVOIR MECeF (Direction, 06/12/2026 ; E11 corrigé) : jamais une simple bascule de statut. L'avoir porte TOUT ce qui reste
    // de la pièce (son montant imputé moins les avoirs déjà émis) ; il naît « en attente » et le poste le transmet comme facture d'avoir (référence : le code MECeF de la
    // facture). La facture garde son état « normalisée » : une pièce certifiée est immuable.
    if (mecefActif && porteBlocFiscal(facture)) {
      final deja = avoirs.where((a) => a['statut'] != 'archive' && a['factureId'] == facture['id']).fold(0.0, (s, a) => s + nombreOuZero(a['montant']));
      final reste = montantImputeDeLaPiece(facture) - deja;
      if (!(reste > 0)) {
        throw RefusOperation(
            '$codeAnnulationDejaContrepassee : la facture ${facture['numero']} est déjà entièrement contre-passée par ses avoirs ; il ne reste rien à annuler. Geste : consulter ses avoirs (« Factures d’avoir »).');
      }
      final motif = '${saisie['motif'] ?? ''}';
      try {
        avoir = emettreAvoir(
          facture: facture,
          idAvoir: idAvoir,
          lignes: [
            {'designation': 'Annulation de la facture ${facture['numero']}${motif.isEmpty ? '' : ' : $motif'}', 'montant': reste}
          ],
          motif: motifsMoteurAvoir['annulation']!,
          observations: motif,
          remboursement: facture['clientLibre'] == true ? 'especes' : 'creance',
          date: '${saisie['date']}',
          origine: 'caisse',
          horodatage: horodatage,
          jour: jour.isEmpty ? '${saisie['date']}' : jour,
          utilisateur: utilisateur,
          mecefActif: mecefActif,
          facturesMere: facturesMere,
          avoirs: avoirs,
          compteCreance: compteCreance,
        );
      } on RefusAvoir catch (r) {
        throw RefusOperation(r.motif);
      }
      v['avoirId'] = idAvoir;
      v['avoirNumero'] = avoir.avoir['reference'];
      patch = {'statutPaiement': 'impayee', 'annulee': true, 'annuleeParAvoir': avoir.avoir['reference']};
    } else {
      patch = {
        'statutPaiement': 'impayee',
        // MECeF fermé, le statut fiscal n'est pas touché : aucune notification de rejet ne doit naître (PRD Baguidi, P0-5).
        // Décision de la Direction du 06/12/2026 : une pièce JAMAIS normalisée puis annulée est « Sans objet » au registre fiscal (et non « rejetée » : la DGI n'a rien refusé).
        if (mecefActif) 'statutMecef': 'sans_objet',
        'annulee': true
      };
    }
  }
  return OperationEnregistree(
      remboursement: v, avoir: avoir, patchFacture: patch);
}
