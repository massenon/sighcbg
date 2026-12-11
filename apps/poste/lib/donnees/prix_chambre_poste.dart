import 'package:sigh_domaine/sigh_domaine.dart';

import 'magasin.dart';
import 'tarifs_poste.dart';

/// LE PRIX DE LA JOURNÉE D'UNE CHAMBRE (Direction, 02/12/2026) : la journée d'hébergement est une PRESTATION du référentiel de prix unique (famille `HOSPITALISATION`, codes `HO01`,
/// `HO02`… dans l'ordre des types de chambre de la nomenclature), exactement celle que lisent « Chambres & lits », le plan des lits, la facturation de l'hospitalisation, la facture de
/// sortie et le pilotage ([TarifsPoste.typesChambre]). Le prix est donc celui du TYPE de la chambre (Standard, VIP, VVIP) : toutes les chambres d'un type partagent la même journée.
///
/// Ce fichier ne porte AUCUN prix : il ouvre l'identité d'une journée « sans prix, à valider » quand elle manque, et il PROPOSE un prix par le moteur des prix (une version AJOUTÉE, datée,
/// jamais une réécriture ; refus nommés du moteur). Aucun montant de départ n'est inventé.
class PrixChambrePoste {
  const PrixChambrePoste._();

  /// Les types de chambre de la nomenclature en service (`typesChambre` du référentiel, sinon la nomenclature du domaine), dans l'ordre qui fonde les codes.
  static List<({String id, String label})> types(Magasin m) {
    final ref = m.referentiel('typesChambre');
    if (ref.isNotEmpty) return [for (final t in ref) (id: '${t['id']}', label: '${t['label'] ?? t['id']}')];
    return [for (final t in hosTypesChambre) (id: t.id, label: t.label)];
  }

  /// Le code de la prestation « journée » d'un type de chambre (`HO01`…), ou `null` si le type est inconnu.
  static String? codeJournee(Magasin m, String type) {
    final ts = types(m);
    final i = ts.indexWhere((t) => t.id == type);
    if (i < 0) return null;
    final n = i + 1;
    return 'HO${n < 10 ? '0' : ''}$n';
  }

  static String libelleJournee(String label) => 'Journée d’hospitalisation — chambre $label';

  /// Ouvre, pour chaque type de chambre, l'identité de la prestation « journée » si elle manque (sans prix : « à valider » à « Tarifs et prix » et au catalogue). N'écrit jamais de version ;
  /// n'écrase rien ; rejouable. À jouer sur la mère ou un poste autonome (famille R). Rend les codes ouverts.
  static List<String> assurerJournees(Magasin m) {
    final h = TarifsPoste.lire(m);
    final ouverts = <String>[];
    for (final t in types(m)) {
      final code = codeJournee(m, t.id)!;
      if (h.parCode[code] != null) continue;
      m.collection(tarCollectionTarifs).inserer({
        'id': code,
        'code': code,
        'codeActe': code,
        'libelle': libelleJournee(t.label),
        'famille': 'HOSPITALISATION',
        'secteur': 'Hospitalisation',
        'statut': 'actif',
        'source': 'Ouverte avec le type de chambre, sans prix (à valider) : la journée se tarife à « Chambres & lits » ou à « Tarifs et prix »',
      });
      ouverts.add(code);
    }
    if (ouverts.isNotEmpty) m.journaliser('Journées d’hospitalisation ouvertes sans prix', 'CFG', 'prix', ouverts.join(', '), null, {'journees': ouverts.length});
    return ouverts;
  }

  /// Le prix en vigueur de la journée du type à [jour] : non assuré et assuré. `null` : pas de prix en vigueur (jamais un zéro).
  static ({num na, num pa})? prixDuJour(Magasin m, String type, DateTime jour) {
    final code = codeJournee(m, type);
    if (code == null) return null;
    final h = TarifsPoste.lire(m);
    final p = h.parCode[code];
    if (p == null) return null;
    final s = h.instantane(p, tarIso(jour));
    if (s == null || s.na == null) return null;
    return (na: s.na as num, pa: s.etatAssure == 'montant' && s.pa != null ? s.pa as num : s.na as num);
  }

  /// Pose le prix de la journée du type : ouvre l'identité si besoin, puis propose une NOUVELLE version datée du jour (assuré identique si [prixAssure] est `null`). Le moteur décide :
  /// détenteur du geste « décider un prix », la version naît valide ; sinon elle attend le Oui de la Direction. Rend le refus (code, motif, geste) ou `null`. Un prix inchangé n'est pas un refus.
  static String? poserPrix(TarifsPoste moteur, Magasin m, {required String type, required num prixNonAssure, num? prixAssure, required DateTime jour}) {
    final code = codeJournee(m, type);
    if (code == null) return 'Le type de chambre « $type » est inconnu de la nomenclature. Choisir une catégorie de la liste.';
    if (prixNonAssure <= 0) return 'Le prix de la journée doit être positif (FCFA). Saisir un montant, ou laisser le champ vide pour dire « à valider ».';
    final assure = prixAssure ?? prixNonAssure;
    if (assure < 0) return 'Le prix assuré ne peut pas être négatif.';
    final label = types(m).firstWhere((t) => t.id == type).label;
    final existe = TarifsPoste.lire(m).parCode[code] != null;
    final iso = tarIso(jour);
    final r = moteur.proposer(DemandeProposition(
      code: code,
      prixNonAssure: prixNonAssure,
      prixAssure: assure,
      etatAssure: assure == prixNonAssure ? 'unique' : 'montant',
      dateEffet: iso,
      motif: 'Prix de la journée d’hébergement, chambre $label (écran « Chambres & lits »)',
      valider: moteur.peutDecider,
      creation: existe ? null : {'libelle': libelleJournee(label), 'famille': 'HOSPITALISATION', 'secteur': 'Hospitalisation', 'source': 'Écran « Chambres & lits »'},
      assurable: existe ? null : true,
    ));
    final refus = r.refus;
    if (refus == null) return null;
    if (refus.code == 'PRIX_INCHANGE') return null;
    return '${refus.motif} ${refus.geste}';
  }
}
