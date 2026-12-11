import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/lecture_factures_poste.dart' show avecServiceDesLignes;
import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m8/commun.dart' show mecefEnService;
import 'cs_commun.dart' show stockDe;
import 'praticiens_commun.dart' show praticiens, praticienPrescrit, libelleDePraticien, agentsEnPoste;
import 'sp_prestataire_externe.dart';

/// Briques communes des spécialités (PRD P0-12) : la collection `specialites`, les listes de choix, le formulaire ENGENDRÉ du modèle d'une fiche, et
/// l'enregistrement d'une consultation spécialisée (la pièce, sa facture). Les règles vivent dans `packages/domaine/lib/src/specialites/`.
///
/// UNE SEULE MÉCANIQUE : aucun de ces gestes ne nomme une spécialité. Ajouter une quinzième fiche suffit à faire naître son ruban, son hub, son formulaire,
/// son agenda et ses statistiques.

CollectionMagasin colSpecialites(Magasin m) => m.collection('specialites');

/// Les spécialités ACTIVES, dans l'ordre de la clinique. Une fiche archivée (RG-14) n'apparaît plus au ruban ; ses consultations restent lisibles.
List<Fiche> specialitesActives(Magasin m) =>
    trierPar<Fiche>(colSpecialites(m).actives, (f) => (f['ordre'] as num?) ?? 9999);

Fiche? specialiteDeCode(Magasin m, String code) =>
    colSpecialites(m).actives.where((f) => f['code'] == code).firstOrNull;

String libelleSpec(Fiche f) => '${f['libelle'] ?? f['code']}';

/// Les praticiens qu'on peut choisir pour une spécialité (07/12/2026) : LA lecture partagée des praticiens (`praticiens()`, soignants habilités et personnel RH, sans
/// doublon), jamais un filtre sur une fonction écrite ici.
///  * la fiche RATTACHE des praticiens (identifiants du personnel ou des soignants) : ce sont eux, quelle que soit leur fonction (kinésithérapeute, orthophoniste…) ;
///  * la fiche peut déclarer les FONCTIONS admises (`fonctionsPraticiens`, une donnée) : les agents actifs de ces fonctions s'ajoutent ;
///  * sans rattachement, les praticiens qui PRESCRIVENT (capacité lue de la table des habilitations métier) et ceux des fonctions déclarées — une information, pas un
///    oubli : la fiche n'a pas à être tenue à jour pour qu'on puisse consulter.
/// Chaque praticien porte son IDENTIFIANT (`id`) : c'est lui que les listes mémorisent (deux homonymes restent deux personnes).
List<Fiche> praticiensDe(Magasin m, Fiche spec) {
  final tous = praticiens(m, personnelDabord: true);
  final ids = {for (final p in tous) '${p['id']}'};
  final noms = {for (final p in tous) normaliser('${p['nomComplet']}')};
  final fonctions = {for (final x in (spec['fonctionsPraticiens'] as List? ?? const [])) '$x'};
  final rattaches = {for (final x in (spec['praticiens'] as List? ?? const [])) '$x'};
  // Les agents que `praticiens()` ne retient pas (fonction sans capacité de prescrire ni d'exécuter) mais que la fiche rattache ou admet par leur fonction — JAMAIS un agent
  // sorti (Spécification Spécialités, Direction, 08/12/2026 : praticiens lus au personnel RH, sans doublon ni agent sorti).
  final autres = <Fiche>[
    for (final e in agentsEnPoste(m))
      if (!ids.contains('${e['id']}') && (rattaches.contains('${e['id']}') || fonctions.contains('${e['fonction']}')) && noms.add(normaliser('${e['nomComplet'] ?? '${e['nom'] ?? ''} ${e['prenom'] ?? ''}'}')))
        {'id': e['id'], 'personnelId': e['id'], 'nomComplet': '${e['nomComplet'] ?? '${e['nom'] ?? ''} ${e['prenom'] ?? ''}'}'.trim(), 'poste': '${e['poste'] ?? ''}'.trim(), 'fonction': e['fonction'], 'qualite': e['fonction'], 'origine': 'personnel'}
  ];
  final candidats = [for (final p in tous) if (praticienPrescrit(p) || fonctions.contains('${p['fonction'] ?? p['qualite']}')) p, ...autres];
  if (rattaches.isEmpty) return candidats;
  final choisis = [for (final p in [...tous, ...autres]) if (rattaches.contains('${p['id']}') || rattaches.contains('${p['personnelId'] ?? ''}')) p];
  return choisis.isEmpty ? candidats : choisis;
}

/// Les options de la liste « Praticien » : la VALEUR est l'identifiant du praticien, le libellé son nom (et son poste).
List<OptionChamp> optionsPraticiens(Magasin m, Fiche spec) => [for (final p in praticiensDe(m, spec)) OptionChamp('${p['id']}', libelleDePraticien(p))];

/// Le praticien choisi dans une liste : par son IDENTIFIANT ; à défaut (fiche ou rendez-vous écrit avant l'identifiant), par son nom. Rend le nom écrit sur la pièce et
/// l'identifiant mémorisé (celui de la fiche du personnel quand il existe).
({String nom, String? id}) praticienChoisi(Magasin m, Fiche spec, Object? valeur) {
  final v = '${valeur ?? ''}'.trim();
  if (v.isEmpty) return (nom: '', id: null);
  final liste = praticiensDe(m, spec);
  final p = liste.where((x) => '${x['id']}' == v).firstOrNull ?? liste.where((x) => '${x['nomComplet']}' == v).firstOrNull;
  if (p == null) {
    final e = agentsEnPoste(m).where((x) => '${x['id']}' == v || x['nomComplet'] == v).firstOrNull;
    return e == null ? (nom: v, id: null) : (nom: '${e['nomComplet']}', id: '${e['id']}');
  }
  return (nom: '${p['nomComplet']}', id: '${p['personnelId'] ?? p['id']}');
}

/// La valeur à présélectionner dans la liste « Praticien » pour une fiche déjà écrite (rendez-vous honoré) : son identifiant, à défaut celui qu'on retrouve par le nom.
String? valeurPraticien(Magasin m, Fiche spec, Fiche fiche) {
  final id = '${fiche['praticienId'] ?? fiche['medecinId'] ?? ''}';
  final liste = praticiensDe(m, spec);
  if (id.isNotEmpty) {
    final p = liste.where((x) => '${x['id']}' == id || '${x['personnelId'] ?? ''}' == id).firstOrNull;
    if (p != null) return '${p['id']}';
  }
  return liste.where((x) => '${x['nomComplet']}' == '${fiche['medecin'] ?? ''}').map((x) => '${x['id']}').firstOrNull;
}

List<OptionChamp> optionsPatients(Magasin m) => [
      for (final p in trierPar<Fiche>(m.collection('patients').actives, (p) => p['code']))
        OptionChamp('${p['code']}', '${p['code']} — ${p['nom']} ${p['prenom']}')
    ];

Fiche? patientParCode(Magasin m, Object? code) =>
    m.collection('patients').actives.where((p) => p['code'] == code).firstOrNull;

/// Les champs du modèle d'une fiche, en champs du kit : LE générateur (`specChampsDepuisModele`) fait le travail, ceci ne fait que le traduire.
List<ChampDef> champsDeModeleSpec(Object? modele) => [
      for (final f in specChampsDepuisModele(modele))
        if (f.type == 'section')
          ChampDef.section(f.libelle)
        else
          ChampDef(
              nom: f.nom,
              libelle: f.libelle,
              type: switch (f.type) {
                'nombre' => TypeChamp.nombre,
                'select' => TypeChamp.select,
                // Un texte RÉDIGÉ (question « longtexte », conduite à tenir) : l'éditeur riche, toutes les spécialités (Direction, 25/11/2026) ; un champ court reste simple.
                'textarea' => f.riche ? TypeChamp.texteRiche : TypeChamp.textarea,
                'date' => TypeChamp.date,
                _ => TypeChamp.texte,
              },
              stockageTexte: f.riche,
              requis: f.requis,
              col: f.plein ? ColChamp.plein : ColChamp.demi,
              lignes: f.lignes,
              aide: f.aide,
              options: [for (final o in f.options) OptionChamp(o)])
    ];

/// L'entête commun de la consultation : le patient, le praticien, la date, le motif — puis le formulaire engendré du modèle.
List<ChampDef> champsConsultationSpec(Magasin m, Fiche spec, {Fiche? rdv}) => [
      const ChampDef.section('Consultation'),
      ChampDef(
          nom: 'patientCode',
          libelle: 'Patient (dossier du répertoire)',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          recherche: true,
          options: rdv != null && patientParCode(m, rdv['patientCode']) != null
              ? [for (final o in optionsPatients(m)) if (o.valeur == rdv['patientCode']) o]
              : optionsPatients(m)),
      // Prestation réalisée par une personne de la clinique (le praticien) ou par un prestataire externe (Direction, 23/11/2026) : le praticien ne se choisit que pour la clinique.
      ChampDef(
          nom: 'medecin',
          libelle: 'Praticien',
          type: TypeChamp.select,
          requis: true,
          options: optionsPraticiens(m, spec),
          condition: (controle: 'realisePar', quand: [specRealiseParClinique])),
      const ChampDef(nom: 'date', libelle: 'Date et heure', type: TypeChamp.dateHeure, requis: true),
      // Sur une rangée (Direction, 01/12/2026).
      const ChampDef(nom: 'motif', libelle: 'Motif de la consultation', col: ColChamp.demi),
      ...champsPrestationExterne(m),
      // Le modèle EFFECTIF : celui de la fiche, complété des questions de ses outils (Spécification Spécialités, 08/12/2026).
      ...champsDeModeleSpec(specModeleEffectif(spec)),
    ];

String dateHeureLocale(DateTime d) {
  String p(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${p(d.month)}-${p(d.day)}T${p(d.hour)}:${p(d.minute)}';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La caisse : une prestation tarifée passe par la facture, jamais à côté
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Ce qu'une émission a écrit, et de quoi la défaire.
class EmissionSpec {
  const EmissionSpec(this.factures, this.annuler, {this.note});
  final List<Fiche> factures;

  /// Défait TOUT ce que l'émission a écrit (factures et écritures du comptable) : l'enregistrement d'une consultation est annulable d'un bloc.
  final VoidCallback annuler;

  /// Pourquoi rien n'a été facturé, quand c'est le cas (acte sans tarif : un tiret n'est pas un zéro).
  final String? note;
}

/// La ligne d'une prestation du catalogue, au tarif de la grille pour CE patient (assuré si sa carte est valide à la date : RG-09). `null` si l'acte est
/// absent ou sans tarif — l'appelant le DIT.
({Map<String, Object?>? ligne, String? note}) ligneActe(ContexteEcran c, Fiche patient, String? codeActe, {String? categorie, DateTime? date, String? centreCout}) {
  if (codeActe == null || codeActe.isEmpty) {
    return (ligne: null, note: 'Aucun acte tarifé n’est rattaché : rien à facturer.');
  }
  final m = c.magasin;
  // Une SOURCE : l'acte de la collection `actes` (projection de lecture) ou, à défaut, la prestation du référentiel des prix qui porte ce code d'acte (un acte ouvert aujourd'hui
  // n'est projeté qu'au prochain démarrage : la visite ne l'attend pas).
  final acte = m.collection('actes').actives.where((a) => a['code'] == codeActe).firstOrNull ??
      (() {
        final p = TarifsPoste.prestationActe(m, codeActe);
        return p == null || p['statut'] == 'archive'
            ? null
            : <String, Object?>{'code': codeActe, 'libelle': p['libelle'], 'secteur': p['secteur'] ?? '', 'codeTarif': p['codeGrille']};
      })();
  if (acte == null) return (ligne: null, note: 'L’acte $codeActe n’est pas au catalogue : rien à facturer.');
  final jour = iso(date ?? c.aujourdhui);
  final assure = carteValide(patient, m.collection('couverturesAssurance').actives, jour);
  // Le prix est celui de la version EN VIGUEUR à la date de la PIÈCE (lot TAR), jamais celui d'aujourd'hui quand la pièce est datée d'un autre jour.
  final pr = csTarifPrix(stockDe(c), acte['codeTarif'], assure, date: jour);
  if (pr.montant == null) {
    return (ligne: null, note: 'L’acte « ${acte['libelle']} » n’a pas de tarif à la grille : rien n’a été facturé (un tiret n’est pas un zéro).');
  }
  // Le groupe de taxe DGI est celui de la PRESTATION tarifée (une source : la fiche `tarifs`) ; le centre de coût, celui de la SPÉCIALITÉ quand elle en porte un
  // (Spécification Spécialités, Direction, 08/12/2026), sinon celui de la prestation.
  final prestation = TarifsPoste.prestationActe(m, codeActe);
  final l = ligneSaisie(
      nature: 'acte',
      designation: '${acte['libelle']}',
      quantite: 1,
      prixUnitaire: pr.montant!,
      secteur: '${acte['secteur']}',
      groupeTaxePrestation: mecefGroupeTaxeDePrestation(prestation));
  final cc = (centreCout ?? '').trim().isNotEmpty ? centreCout!.trim() : '${prestation?['centreCout'] ?? ''}'.trim();
  return (ligne: {...l, 'categorie': categorie ?? l['categorie'], 'acteCode': codeActe, if (cc.isNotEmpty) 'centreCout': cc}, note: null);
}

/// L'émission d'une facture par le moteur UNIQUE (`emettreFacture`) : répartition assureur / patient par ligne (RG-09), pièces `-A` / `-B`, série annuelle,
/// et la créance constatée au comptable en brouillon (RG-10 contrôlé par le moteur). La pièce naît NON réglée : c'est la caisse qui encaisse.
EmissionSpec emettrePiece(ContexteEcran c, Fiche patient, List<Map<String, Object?>> lignes, String type, {Map<String, Object?> complement = const {}}) {
  final m = c.magasin;
  final jour = iso(c.aujourdhui);
  final r = emettreFacture(
    patient: patient,
    lignes: lignes,
    dateRepartition: jour,
    dateFacture: jour,
    type: type,
    mode: 'especes',
    rangDebut: rangSerieFactures(prefixeSerieFacture(proforma: false, dateFacture: jour), m.collection('factures').toutes) - 1,
    reglement: 0,
    mecefActif: mecefEnService(m),
    couvertures: m.collection('couverturesAssurance').actives,
    souscripteurs: m.collection('souscripteurs').actives,
    garanties: m.collection('garanties').actives,
  );
  final annulations = <VoidCallback>[];
  final creees = <Fiche>[];
  var rang = 0;
  for (final p in r.pieces) {
    final fiche = {...p, ...complement}..remove('mecef');
    if (p['mecef'] == true) {
      fiche['numeroMecef'] = numeroMecefSimule(c.aujourdhui.millisecondsSinceEpoch % 100000 + rang++);
      fiche['mecefSimule'] = true; // numéro fabriqué : jamais présenté comme fiscal (E5252)
    }
    fiche['statut'] = 'actif';
    final ins = m.collection('factures').inserer(avecServiceDesLignes(m, fiche), prefixe: 'FAC');
    creees.add(ins.fiche);
    annulations.add(ins.annuler);
    final ecrs = m.collection('ecritures');
    for (final e in ecritureEncaissement(ins.fiche, 0.0, jour, ecrs.actives)) {
      annulations.add(ecrs.inserer(e, prefixe: 'ECR').annuler);
    }
  }
  return EmissionSpec(creees, () {
    for (final u in annulations.reversed) {
      u();
    }
  });
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'enregistrement d'une consultation spécialisée
// ---------------------------------------------------------------------------------------------------------------------------------------------

class ConsultationEnregistree {
  const ConsultationEnregistree(this.consultation, this.emission, this.annuler);
  final Fiche consultation;
  final EmissionSpec? emission;
  final VoidCallback annuler;
}

/// LE geste unique : une consultation spécialisée s'enregistre ici, quel que soit l'écran qui l'ouvre. Lève [RefusSpec] — rien n'est alors écrit.
///
///  * le patient doit exister au répertoire ; le diagnostic est obligatoire et les nombres restent dans les bornes du modèle (`specRefusSaisie`) ;
///  * la consultation s'écrit dans le registre des consultations, donc au DOSSIER du patient, avec la spécialité ;
///  * l'acte de consultation de la fiche, s'il est tarifé, passe par la caisse (facture non réglée) ;
///  * [existante] : le rendez-vous qu'on honore — il DEVIENT la consultation (un rendez-vous honoré EST la consultation : en créer une seconde la compterait
///    deux fois).
ConsultationEnregistree enregistrerConsultationSpec(ContexteEcran c, Fiche spec, Map<String, Object?> valeurs, {Fiche? existante}) {
  final m = c.magasin;
  final patient = patientParCode(m, valeurs['patientCode']);
  if (patient == null) throw RefusSpec('Patient introuvable au répertoire : ${valeurs['patientCode']}.');
  // Le modèle EFFECTIF (questions des outils comprises) : bornes et réponses (Spécification Spécialités, 08/12/2026).
  final modele = specModeleEffectif(spec);
  final refus = specRefusSaisie(modele, valeurs);
  if (refus != null) throw RefusSpec(refus);
  final saisie = specSeparer(modele, valeurs);
  // Les règles des OUTILS que la fiche déclare (07/12/2026) : réfraction dans ses bornes, séance pointée dans la prescription (numérotée d'office).
  final outils = specOutilsDe(spec);
  if (outils.contains('refraction')) {
    final rr = specRefusRefraction(saisie.reponses);
    if (rr != null) throw RefusSpec('${rr.code} — ${rr.motif} ${rr.geste}');
  }
  // Pédiatrie sécurisée (08/12/2026) : l'aide de posologie est BLOQUÉE quand le médicament correspond à une allergie du dossier (contrôle de la prescription).
  if (outils.contains('posologie')) {
    final ra = specRefusPosologieAllergie(patient, saisie.reponses);
    if (ra != null) throw RefusSpec('${ra.code} — ${ra.motif} ${ra.geste}');
  }
  if (outils.contains('seances')) {
    final etat = specEtatSeances(m.collection('consultations').actives,
        patientCode: '${patient['code']}', specialite: '${spec['code']}', alerteAvant: (spec['seancesAlerteAvant'] as num?)?.toInt());
    final rs = specRefusPointage(etat, nouvellesPrevues: saisie.reponses['seances_prevues']);
    if (rs != null) throw RefusSpec('${rs.code} — ${rs.motif} ${rs.geste}');
    // Le quota de l'accord préalable de l'assurance (08/12/2026) : série clôturée ou accord épuisé, la séance est refusée et nommée.
    final suivi = specSuiviSeances(m.collection('consultations').actives,
        patientCode: '${patient['code']}', specialite: '${spec['code']}', alerteAvant: (spec['seancesAlerteAvant'] as num?)?.toInt());
    final rq = specRefusPointageAccord(suivi, nouvellesPrevues: saisie.reponses['seances_prevues']);
    if (rq != null) throw RefusSpec('${rq.code} — ${rq.motif} ${rq.geste}');
    final ouvre = (saisie.reponses['seances_prevues'] as num? ?? 0) > 0;
    saisie.reponses.putIfAbsent('seance', () => ouvre ? 1 : etat.numeroSuivant);
  }
  final date = DateTime.tryParse('${valeurs['date'] ?? ''}') ?? c.aujourdhui;
  final col = m.collection('consultations');
  final reference = existante != null && '${existante['reference'] ?? ''}'.isNotEmpty
      ? '${existante['reference']}'
      : numeroSuivant('consultation.consultations', date: date, existants: col.toutes);
  // Prestation réalisée par un prestataire externe : résolue (refus nommé) AVANT toute écriture ; sa fiche, son compteur d'actes puis les champs de la prestation s'écrivent ensuite.
  final externe = resoudrePrestationExterne(m, valeurs);
  // Le praticien de la clinique se lit par son IDENTIFIANT (deux homonymes restent deux personnes) ; le nom s'écrit sur la pièce.
  final choisi = externe != null ? null : praticienChoisi(m, spec, valeurs['medecin']);
  final praticien = externe?.nom ?? choisi!.nom;
  final praticienId = choisi?.id;

  final annulations = <VoidCallback>[];
  final champsExterne = externe == null ? const <String, Object?>{} : ecrirePrestationExterne(m, externe, specialite: libelleSpec(spec), date: date, annulations: annulations);
  // La facture d'abord : elle donne le montant que la consultation porte.
  EmissionSpec? emission;
  // L'acte passe en caisse avec le CENTRE DE COÛT de la spécialité (section analytique de sa fiche), sur la ligne et sur la pièce (08/12/2026).
  final centre = '${spec['sectionAnalytique'] ?? ''}'.trim();
  final lg = ligneActe(c, patient, spec['acteConsultation'] as String?, categorie: 'consultation', date: date, centreCout: centre.isEmpty ? null : centre);
  if (lg.ligne != null) {
    emission = emettrePiece(c, patient, [lg.ligne!], specTypeConsultation, complement: {'specialite': '${spec['code']}', if (centre.isNotEmpty) 'centreCout': centre});
    annulations.add(emission.annuler);
  }
  final montant = emission == null ? 0 : emission.factures.fold<num>(0, (a, f) => a + nombreOuZero(f['montantTTC']));
  final fiche = specNouvelleConsultation(
      fiche: spec,
      patient: patient,
      saisie: saisie,
      praticien: praticien,
      praticienId: praticienId,
      date: date,
      reference: reference,
      motif: '${valeurs['motif'] ?? ''}'.trim().isEmpty ? null : '${valeurs['motif']}'.trim(),
      tarif: montant);
  fiche.addAll(champsExterne);
  if (emission != null) {
    fiche['factureId'] = emission.factures.first['id'];
    fiche['factureNumero'] = emission.factures.first['numero'];
  }
  final Fiche ecrite;
  if (existante != null) {
    annulations.add(col.mettreAJour(existante['id'], fiche));
    ecrite = col.parId(existante['id']) ?? fiche;
  } else {
    final ins = col.inserer(fiche, prefixe: 'CON');
    annulations.add(ins.annuler);
    ecrite = ins.fiche;
  }
  if (emission != null) {
    for (final f in emission.factures) {
      m.collection('factures').mettreAJour(f['id'], {'consultationId': ecrite['id']});
    }
  }
  return ConsultationEnregistree(
      ecrite,
      emission == null && lg.note != null ? EmissionSpec(const [], () {}, note: lg.note) : emission,
      () {
        for (final u in annulations.reversed) {
          u();
        }
      });
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le compte rendu verrouillé après validation, la demande de renouvellement de l'accord (Spécification Spécialités, Direction, 08/12/2026)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// VALIDE le compte rendu d'une consultation de spécialité : il est ensuite VERROUILLÉ (`CR_VERROUILLE`). Rend l'annulation ; lève [RefusSpec] sans rien écrire.
VoidCallback validerCrSpec(ContexteEcran c, Fiche consultation) {
  final r = specRefusValidationCr(consultation);
  if (r != null) throw RefusSpec('${r.code} — ${r.motif} ${r.geste}');
  return c.magasin.collection('consultations').mettreAJour(consultation['id'], specValidationCr(auteur: acteur(c).nom, maintenant: c.aujourdhui));
}

/// MODIFIE la conclusion (diagnostic, conduite à tenir) d'un compte rendu NON validé ; un compte rendu validé est refusé et nommé.
VoidCallback modifierCrSpec(ContexteEcran c, Fiche consultation, {required String diagnostic, String? conduite, String? conduiteRiche}) {
  final r = specRefusModificationCr(consultation);
  if (r != null) throw RefusSpec('${r.code} — ${r.motif} ${r.geste}');
  if (diagnostic.trim().isEmpty) throw const RefusSpec('CR_SANS_CONCLUSION — Le compte rendu ne porte aucun diagnostic. Rédiger le diagnostic.');
  final neuve = (conduite ?? '').trim();
  return c.magasin.collection('consultations').mettreAJour(consultation['id'], {
    'diagnostic': diagnostic.trim(),
    'conduite': neuve,
    // La conduite modifiée à l'éditeur riche (RD-N76, 09/12/2026) garde sa mise en forme ; réécrite en texte simple, elle perd celle d'avant (la pièce imprimerait sinon
    // l'ancienne version).
    if (conduiteRiche != null)
      'conduiteRiche': conduiteRiche.trim().isEmpty ? null : conduiteRiche
    else if (neuve != '${consultation['conduite'] ?? ''}'.trim())
      'conduiteRiche': null,
  });
}

/// DEMANDE le renouvellement de la prise en charge de la série en cours (écrit sur la consultation qui ouvre la série). Rend l'annulation ; lève [RefusSpec].
VoidCallback demanderRenouvellementSpec(ContexteEcran c, Fiche spec, String patientCode, Object? seancesDemandees) {
  final m = c.magasin;
  final s = specSuiviSeances(m.collection('consultations').actives,
      patientCode: patientCode, specialite: '${spec['code']}', alerteAvant: (spec['seancesAlerteAvant'] as num?)?.toInt());
  final d = specDemandeRenouvellement(s, auteur: acteur(c).nom, maintenant: c.aujourdhui, seancesDemandees: seancesDemandees);
  if (d.refus != null) throw RefusSpec('${d.refus!.code} — ${d.refus!.motif} ${d.refus!.geste}');
  return m.collection('consultations').mettreAJour(s.etat.serieId, d.patch!);
}

class RefusSpec implements Exception {
  const RefusSpec(this.message);
  final String message;
  @override
  String toString() => message;
}
