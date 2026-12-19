import '../format/recherche.dart' show normaliser;
import '../import/moteur_import.dart';
import 'adm_regles.dart' show admDisponibilites, admTypesAmbulance;

/// LE JEU D'IMPORT DU RÉPERTOIRE DES AMBULANCES (vague 3, Direction, 06/12/2026, écran 7) : le modèle, le contrôle et l'exécution passent par le MOTEUR
/// d'import commun (`moteur_import.dart`) — mêmes refus nommés, même lot annulable. Une ligne = un véhicule ou une structure : désignation, type, téléphone,
/// contact, base, disponibilité, immatriculation et échéances (assurance, visite technique).
///
/// Aucun numéro n'est inventé : une structure sans téléphone s'importe « à compléter » et le dit. Une immatriculation désigne un seul véhicule ; une même
/// désignation ne s'importe pas deux fois (« Ignorer les existants » est offert : le répertoire est une référence qu'on enrichit).
///
/// L'écran d'import propre (`imp-ambulances`) s'ajoute à la navigation du poste et à la liste `jeuxImport` (hunks décrits dans la note de la vague) ; le jeu
/// se joue déjà entier par le moteur (tests du domaine).
const String admEcranImportAmbulances = 'imp-ambulances';

String _n(Object? s) => normaliser(s);

ColonneImport _col(String cle, String label, String type, {bool obligatoire = false, List<ValeurListe> Function(dynamic ctx)? liste, int? longueurMax, Object? exemple, String? aide}) =>
    ColonneImport(cle, label, type, obligatoire: obligatoire, liste: liste, longueurMax: longueurMax, exemple: exemple, aide: aide);

final JeuImport jeuAmbulances = JeuImport(
  id: 'ambulances',
  ecran: admEcranImportAmbulances,
  libelle: 'Importation du répertoire des ambulances',
  module: 'IMP',
  statut: 'supporte',
  description:
      'Le répertoire des ambulances : véhicules de la clinique, structures partenaires, services publics et transporteurs, avec leurs numéros, leur disponibilité et, pour un véhicule de la clinique, son immatriculation et ses échéances d’assurance et de visite technique.',
  source: 'Liste tenue par l’accueil et la Direction ; un numéro absent n’est jamais inventé (la fiche s’importe « à compléter »).',
  cibles: const ['ambulances'],
  ignorable: true,
  fichierModele: 'modele-import-ambulances',
  gesteExiste: 'Retirez la ligne ou cochez « Ignorer les existants » : une ambulance déjà au répertoire se corrige à l’écran du répertoire.',
  colonnes: [
    _col('libelle', 'Désignation', 'texte', obligatoire: true, longueurMax: 120, exemple: 'Ambulance 1 — véhicule de la clinique'),
    _col('type', 'Type', 'liste', obligatoire: true, liste: (_) => [for (final t in admTypesAmbulance) ValeurListe(t.code, t.libelle)], exemple: 'Ambulance de la clinique'),
    _col('telephone', 'Téléphone', 'texte', longueurMax: 30, aide: 'Vide : la fiche s’importe « à compléter » (aucun numéro n’est inventé).'),
    _col('contact', 'Personne à demander', 'texte', longueurMax: 80),
    _col('base', 'Base ou localisation', 'texte', longueurMax: 80, exemple: 'Base de la clinique'),
    _col('disponibilite', 'Disponibilité', 'liste', liste: (_) => [for (final d in admDisponibilites) ValeurListe(d.code, d.libelle)], exemple: 'Disponible', aide: 'Vide : « Indisponible » (le plus prudent, tant que personne n’a vérifié).'),
    _col('immatriculation', 'Immatriculation', 'texte', longueurMax: 20, aide: 'Pour un véhicule de la clinique : une immatriculation désigne un seul véhicule.'),
    _col('echeanceAssurance', 'Échéance de l’assurance', 'date'),
    _col('echeanceVisite', 'Échéance de la visite technique', 'date'),
    _col('capacite', 'Capacité et équipement', 'texte', longueurMax: 160, exemple: 'Brancard, oxygène'),
    // La fiche du répertoire (08/12/2026) porte aussi un second numéro et des observations : colonnes facultatives, un fichier d'avant s'importe encore sans elles.
    _col('telephone2', 'Second numéro', 'texte', longueurMax: 30, aide: 'Facultatif. Aucun numéro n’est inventé.'),
    _col('observations', 'Observations', 'texte', longueurMax: 300),
  ],
  contexte: (port) => {
    'libelles': {for (final a in port.toutes('ambulances')) _n(a['libelle']): a},
    'immatriculations': {
      for (final a in port.toutes('ambulances'))
        if (_n(a['immatriculation']).isNotEmpty) _n(a['immatriculation']): a
    },
  },
  cle: (v) => [_n(v['libelle'])],
  existe: (v, ctx) {
    final a = (ctx['libelles'] as Map)[_n(v['libelle'])] as Map?;
    return a != null ? 'l’ambulance « ${a['libelle']} » est déjà au répertoire' : null;
  },
  regles: (v, ctx, sc, n) {
    final pb = <ProblemeImport>[];
    final immat = _n(v['immatriculation']);
    if (immat.isNotEmpty) {
      final deja = (ctx['immatriculations'] as Map)[immat] as Map?;
      if (deja != null) {
        pb.add(constat('Immatriculation', v['immatriculation'], 'IMMATRICULATION_TENUE', importRefus, 'l’immatriculation est déjà portée par « ${deja['libelle']} »', 'Corrigez l’immatriculation : elle désigne un seul véhicule.'));
      }
      final vues = (sc['immatriculations'] ??= <String, int>{}) as Map<String, int>;
      if (vues[immat] != null) {
        pb.add(constat('Immatriculation', v['immatriculation'], 'IMMATRICULATION_DOUBLEE', importRefus, 'la même immatriculation figure déjà ligne ${vues[immat]}', 'Une immatriculation désigne un seul véhicule.'));
      } else {
        vues[immat] = n;
      }
      if (v['type'] != 'clinique') {
        pb.add(constat('Immatriculation', v['immatriculation'], 'IMMATRICULATION_HORS_CLINIQUE', importAvertissement, 'une immatriculation n’est suivie que pour un véhicule de la clinique', 'Vérifiez le type, ou laissez l’immatriculation vide.'));
      }
    }
    if ('${v['telephone'] ?? ''}'.trim().isEmpty) {
      pb.add(constat('Téléphone', '', 'TELEPHONE_A_COMPLETER', importAvertissement, 'aucun numéro : la fiche s’importe « à compléter »', 'Renseignez le numéro que l’accueil compose dès qu’il est connu.'));
    }
    return pb;
  },
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    for (final l in lignes) {
      final v = l.v;
      final tel = '${v['telephone'] ?? ''}'.trim();
      ecrireFiche('ambulances', {
        'libelle': v['libelle'],
        'type': v['type'],
        if (tel.isNotEmpty) 'telephone': tel,
        if (v['contact'] != null) 'contact': v['contact'],
        if (v['base'] != null) 'base': v['base'],
        'disponibilite': v['disponibilite'] ?? 'indisponible',
        if (v['immatriculation'] != null) 'immatriculation': v['immatriculation'],
        if (v['echeanceAssurance'] != null) 'echeanceAssurance': v['echeanceAssurance'],
        if (v['echeanceVisite'] != null) 'echeanceVisite': v['echeanceVisite'],
        if (v['capacite'] != null) 'capacite': v['capacite'],
        if (v['telephone2'] != null) 'telephone2': v['telephone2'],
        if (v['observations'] != null) 'observations': v['observations'],
        'aCompleter': tel.isEmpty,
        'source': tel.isEmpty ? 'Importé — numéro à renseigner' : 'Importé',
      });
    }
  },
  dependances: (lot, port) {
    final ids = {for (final e in (lot['ecrits'] as List).cast<Map>()) if (e['collection'] == 'ambulances') e['id']};
    final m = port.actives('ambulance').where((x) => ids.contains(x['vehiculeId'])).firstOrNull;
    return m == null ? null : DependanceImport('VEHICULE_ENGAGE', 'le véhicule est déjà engagé dans la mission ${m['reference']}', 'Le lot ne peut pas être retiré sous une mission : corrigez la fiche à l’écran du répertoire.');
  },
);
