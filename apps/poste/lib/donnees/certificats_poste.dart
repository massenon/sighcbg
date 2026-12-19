import 'package:sigh_domaine/sigh_domaine.dart'
    show cleCaissePrixProposeDepart, colModelesCertificat, patAuteurModelePropose, patPlanSemisModeles, patSigleDirection, patValideurModeleDefaut, tarCollectionTarifs, tarCollectionVersions, tarIso;

import '../core/service_parametres.dart' show seuilClinique;
import 'magasin.dart';
import 'tarifs_poste.dart';

/// LES CERTIFICATS ET ATTESTATIONS PROPOSÉS À UN POSTE NEUF (Direction, 01/12/2026).
///
/// La Direction a remis la liste des treize pièces que la clinique délivre ; chacune naît comme TYPE de pièce certifiante (sigle, intitulé, direction émettrice) avec une prestation de la famille
/// CERTIFICAT et un PRIX PROPOSÉ, VALIDÉ (Direction, 02/12/2026 : plus de « Provisoire ») : aucune grille tarifaire de la clinique n'a été remise, le prix est une proposition de départ que la clinique MODIFIE à sa guise (« Tarifs et prix »
/// ou le bouton « Modifier le prix » de l'écran des types) ; chaque changement ajoute une version datée, l'historique reste lisible. Les types se modifient, s'archivent et s'ajoutent comme tous
/// les autres ; l'écran « Types de pièces certifiantes » refuse d'archiver un type dont une pièce a déjà été délivrée.
///
/// Semence DÉTERMINISTE (identifiants fixes) : jouée une fois, seulement tant que la collection `typesPiece` est VIDE (jamais sur une liste que la clinique a déjà composée, archivée comprise).
class CertificatsPoste {
  const CertificatsPoste._();

  /// Le prix proposé au départ, en FCFA : le paramètre `caisse.prixProposeDepart` en vigueur à [jour] (défaut 5 000, valeur d'attente à valider). À ajuster par la clinique, prix par prix.
  static int prixPropose(Magasin m, DateTime jour) => seuilClinique(m, cleCaissePrixProposeDepart, jour);

  /// Le LIBELLÉ affiché de la direction émettrice (relevé du 07/12/2026 : « la Direction » remplace l'ancien sigle partout où il s'affiche). Le segment
  /// technique du numéro de référence garde sa valeur (une pièce émise ne se réécrit jamais) ; seul ce qui se lit à l'écran change.
  static String libelleDirection(Object? segment) {
    final t = '${segment ?? ''}'.trim();
    final parts = t.split('/').map((x) => x.trim()).toList();
    // 07/12/2026 : le segment des numéros futurs est « DIR » (`patSegmentDirection`) ; l'un et l'autre se lisent « Direction ».
    if (!parts.contains(_ancienSigle) && !parts.contains(patSigleDirection)) return t;
    return parts.map((x) => x == _ancienSigle || x == patSigleDirection ? 'Direction' : x).join(' / ');
  }

  static const String _ancienSigle = 'DA';

  /// (identifiant, sigle, code de la prestation de prix, intitulé, direction émettrice : segment TECHNIQUE du numéro, lu à l'écran par [libelleDirection]).
  /// Les sigles sont distincts : aucune collision à résoudre.
  static const List<(String, String, String, String, String)> types = [
    ('TPC-ATG', 'ATG', 'CERT-ATG', 'Attestation de grossesse', 'DG/DE'),
    ('TPC-CMNI', 'CMNI', 'CERT-CMNI', 'Certificat médical de non-infirmité', 'DG/DE'),
    ('TPC-CMAC', 'CMAC', 'CERT-CMAC', 'Certificat médical d’accouchement', 'DG/DE'),
    ('TPC-CMAP', 'CMAP', 'CERT-CMAP', 'Certificat médical d’aptitude', 'DG/DE'),
    ('TPC-CMHG', 'CMHG', 'CERT-CMHG', 'Certificat médical d’hospitalisation (pour garde-malade)', 'DG/DE'),
    // 07/12/2026 (Direction) : le segment des numéros FUTURS est « DIR » (l'ancien « DA » reste sur les pièces déjà émises, jamais réécrites).
    ('TPC-CMDC', 'CMDC', 'CERT-CMDC', 'Certificat médical de décès', 'DIR'),
    ('TPC-CMGM', 'CMGM', 'CERT-CMGM', 'Certificat médical de genre de mort', 'DIR'),
    ('TPC-CMPN', 'CMPN', 'CERT-CMPN', 'Certificat médical prénuptial', 'CN'),
    ('TPC-CMCBV', 'CMCBV', 'CERT-CMCBV', 'Certificat médical de coups et blessures volontaires', 'CN'),
    ('TPC-CMDPS', 'CMDPS', 'CERT-CMDPS', 'Certificat médical de dispense aux activités physiques et sportives', 'DG/DE'),
    ('TPC-CMNCI', 'CMNCI', 'CERT-CMNCI', 'Certificat médical de non contre-indication aux activités physiques et sportives', 'DM/DIR'),
    ('TPC-CMV', 'CMV', 'CERT-CMV', 'Certificat médical de visite', 'DG/DE'),
    ('TPC-CMAT', 'CMAT', 'CERT-CMAT', 'Certificat médical d’arrêt de travail et/ou d’hospitalisation', 'DG/DIR'),
  ];

  /// Sème les types, leurs prestations et leurs prix proposés. Rend le nombre de types créés (0 : la clinique a déjà sa liste). La mère ou un poste autonome écrit ; un fileul reçoit tout par la synchronisation.
  static int amorcer(Magasin m, {DateTime Function()? horloge}) {
    final col = m.collection('typesPiece');
    if (col.toutes.isNotEmpty) return 0;
    final maintenant = (horloge ?? m.horloge)();
    final jour = tarIso(maintenant);
    final prix = prixPropose(m, maintenant);
    final prestations = m.collection(tarCollectionTarifs);
    final versions = m.collection(tarCollectionVersions);
    final h = TarifsPoste.lire(m);
    final connus = {for (final p in prestations.toutes) '${p['code']}'.toUpperCase()};
    var n = 0;
    for (final (id, sigle, code, libelle, direction) in types) {
      // Une prestation déjà au référentiel (le catalogue de départ en porte certaines, sans prix) n'est ni recréée ni réécrite : seul le prix manquant est proposé.
      if (!connus.contains(code.toUpperCase())) {
        prestations.ajouterSansJournal({
          'id': code,
          'code': code,
          'codeGrille': code,
          'libelle': libelle,
          'famille': 'CERTIFICAT',
          'statut': 'actif',
          // Couverture identique à CERT-APT-2 (SOS seule) : jamais « Non couvert » (Direction, 02/12/2026).
          'assurable': 'sos',
          'typePieceId': id,
          'source': 'Liste des certificats remise par la Direction ; prix validé, modifiable',
        }, notifier: false);
      }
      if (h.versionsDe(code).isEmpty) {
        versions.ajouterSansJournal({
          'id': '$code@$jour@1',
          'code': code,
          'version': 1,
          'prixNonAssure': prix,
          // Prix assuré = prix non assuré (comme CERT-APT-2) ; validé, modifiable ensuite par une nouvelle version datée.
          'prixAssure': prix,
          'etatAssure': 'montant',
          'origine': 'proposition',
          'statut': 'valide',
          'dateEffet': jour,
          'motif': 'Prix de départ validé par la Direction (paramètre caisse.prixProposeDepart), modifiable par une nouvelle version datée.',
          'decidePar': 'Direction',
          'decideLe': jour,
        }, notifier: false);
      }
      col.ajouterSansJournal({
        'id': id,
        'statut': 'actif',
        'sigle': sigle,
        'libelle': libelle,
        'direction': direction,
        'exigeSignataire': true,
        'tarifCode': code,
      }, notifier: false);
      n++;
    }
    if (n > 0) {
      prestations.signaler();
      versions.signaler();
      col.signaler();
      m.journaliser('Certificats proposés : amorce', 'CFG', 'Types de pièces certifiantes', 'liste de la Direction', null, {'types': n, 'prixPropose': prix});
      TarifsPoste.projeter(m, (horloge ?? m.horloge)());
    }
    return n;
  }

  /// Migration idempotente (Direction, 02/12/2026) : un poste déjà amorcé avant la validation porte les prix des certificats en « Provisoire ». Chaque prestation de la famille CERTIFICAT dont
  /// l'UNIQUE version est la proposition de départ, encore provisoire et jamais retouchée, est validée une fois (prix assuré = prix non assuré). Une prestation retouchée, importée ou décidée
  /// n'est jamais touchée. Rend les codes validés.
  static List<String> validerPropositionsProvisoires(Magasin m, {DateTime Function()? horloge}) {
    final h = TarifsPoste.lire(m);
    if (h.vide) return const [];
    final versions = m.collection(tarCollectionVersions);
    final valides = <String>[];
    for (final p in h.tarifs) {
      if (p['famille'] != 'CERTIFICAT') continue;
      final code = '${p['code']}';
      final deja = h.versionsDe(code);
      if (deja.length != 1) continue;
      final v = deja.single;
      if (v['origine'] != 'proposition' || v['provisoire'] != true) continue;
      versions.parId(v['id'])?.addAll({
        'provisoire': false,
        if (v['etatAssure'] == 'unique') ...{'etatAssure': 'montant', 'prixAssure': v['prixNonAssure']},
        'motif': 'Prix de départ validé par la Direction (paramètre caisse.prixProposeDepart), modifiable par une nouvelle version datée.',
      });
      valides.add(code);
    }
    if (valides.isNotEmpty) {
      m.journaliser('Prix de certificats proposés : validés (fin du provisoire)', 'CFG', 'prix', valides.join(', '), null, {'prestations': valides.length});
      versions.signaler();
      TarifsPoste.projeter(m, (horloge ?? m.horloge)());
    }
    return valides;
  }

  /// LES MODÈLES ADOPTÉS D'OFFICE À L'INSTALLATION (décision du 10/12/2026) : au démarrage de la MÈRE (ou d'un poste autonome), chaque type de pièce ACTIF qui correspond à un modèle
  /// proposé et dont la clé de texte n'a AUCUNE version (archivées comprises : un texte retiré par la clinique ne revient pas) reçoit le modèle, daté du jour, avec la mention
  /// « à valider par le Directeur Médical ». Rejoué à chaque démarrage tant qu'un type n'a pas de texte ; idempotent (le plan saute toute clé déjà tenue) ; rien n'est écrasé.
  /// Les fileuls reçoivent ces versions par la synchronisation : ils ne les écrivent jamais eux-mêmes (aucun doublon). Journalisé (RG-12). Rend le nombre de versions écrites.
  static int adopterModelesProposes(Magasin m, {DateTime Function()? horloge}) {
    final maintenant = (horloge ?? m.horloge)();
    final col = m.collection(colModelesCertificat);
    final plan = patPlanSemisModeles(m.collection('typesPiece').actives, col.toutes,
        jour: tarIso(maintenant), par: '$patAuteurModelePropose (installation)', le: maintenant.toUtc().toIso8601String(), valideur: patValideurModeleDefaut);
    final ecrits = [for (final x in plan) if (x.fiche != null) x];
    if (ecrits.isEmpty) return 0;
    for (final x in ecrits) {
      col.inserer(x.fiche!, prefixe: 'MCE');
    }
    m.journaliser('Adoption d’office des modèles de texte proposés (installation)', 'CFG', colModelesCertificat, '${ecrits.length} type(s)', null, {for (final x in ecrits) x.typeId: x.modele.id});
    return ecrits.length;
  }
}
