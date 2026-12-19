import 'package:sigh_domaine/sigh_domaine.dart'
    show HosChambre, HosFiche, hosChambresParDefaut, hosChampTypeLit, hosLitOccupePar, hosLitsObservation, hosPoserChambres, hosRefusChangerTypeLit, hosTypeLit, hosTypeLitObservation;

import 'magasin.dart';

/// Les CHAMBRES et les LITS de la clinique (Direction, 01/12/2026) : des DONNÉES (collections `chambres` et `lits`), modifiables à l'écran « Chambres & lits » (ajouter, modifier, archiver).
/// Le plan que le domaine compte (`hosChambres` : plan des lits, admissions, taux d'occupation, pilotage) est RELU de ces collections à chaque modification : l'écran « Plan des lits » et les
/// chiffres de pilotage suivent sans geste de plus. Le plan d'origine (12 chambres, 19 lits) n'est que la GRAINE d'un poste neuf, à identifiants FIXES : la mère et chaque fileul aboutissent au
/// même état. « Supprimer » = archiver (RG-14), restaurable depuis la Corbeille.
class ChambresPoste {
  const ChambresPoste._();

  static const colChambres = 'chambres';
  static const colLits = 'lits';

  /// Le libellé d'un lit : « A1 LIT1 » (nomenclature de la clinique).
  static String libelleLit(String chambre, int rang) => '$chambre LIT$rang';

  static String _idChambre(String code) => 'CH-${code.replaceAll(' ', '_')}';
  static String _idLit(String libelle) => 'LIT-${libelle.replaceAll(' ', '_')}';

  static final Expando<bool> _attache = Expando('chambres');

  /// Assure les chambres et les lits d'un poste : sème le plan d'origine s'il n'y a encore NI chambre NI lit, pose le plan en vigueur au domaine et le tient à jour à chaque modification
  /// des deux collections. Idempotent (un magasin n'est amorcé qu'une fois) ; appelé au démarrage du poste et à l'ouverture des écrans qui lisent les lits. N'est PAS joué par l'ouverture
  /// d'une collection : le générateur du jeu livré, qui ouvre toutes les collections, ne doit rien semer.
  static void assurer(Magasin m) {
    if (_attache[m] == true) return;
    _attache[m] = true;
    final chambres = m.collection(colChambres), lits = m.collection(colLits);
    if (chambres.toutes.isEmpty && lits.toutes.isEmpty) {
      var rang = 0;
      for (final c in hosChambresParDefaut()) {
        rang++;
        chambres.ajouterSansJournal({'id': _idChambre(c.code), 'statut': 'actif', 'code': c.code, 'type': c.type, 'aile': c.aile, 'ordre': rang}, notifier: false);
        var n = 0;
        for (final l in c.lits) {
          n++;
          lits.ajouterSansJournal({'id': _idLit(l), 'statut': 'actif', 'chambre': c.code, 'code': l, 'ordre': n}, notifier: false);
        }
      }
      chambres.signaler();
      lits.signaler();
    }
    void poser() => hosPoserChambres(lire(m));
    chambres.addListener(poser);
    lits.addListener(poser);
    poser();
  }

  static int _ordre(Fiche f) => f['ordre'] is num ? (f['ordre'] as num).toInt() : 1 << 20;

  /// Le plan en vigueur : les chambres actives, dans l'ordre, chacune avec ses lits actifs D'HOSPITALISATION. F11 (VD-22, 09/12/2026) : un lit de type « observation » n'entre
  /// pas au plan des lits d'hospitalisation (ni admission, ni taux d'occupation) ; il est proposé par « Mise en observation » ([litsObservation]).
  static List<HosChambre> lire(Magasin m) {
    final chambres = [...m.collection(colChambres).actives]..sort((a, b) => _ordre(a).compareTo(_ordre(b)));
    final lits = m.collection(colLits).actives.where((l) => hosTypeLit(l) != hosTypeLitObservation);
    return [
      for (final c in chambres)
        HosChambre('${c['code']}', '${c['type']}', '${c['aile']}', [
          for (final l in (lits.where((l) => '${l['chambre']}' == '${c['code']}').toList()..sort((a, b) => _ordre(a).compareTo(_ordre(b))))) '${l['code']}'
        ])
    ];
  }

  /// F11 : les lits d'observation actifs (fiches de la collection `lits`), dans l'ordre.
  static List<Fiche> litsObservation(Magasin m) => hosLitsObservation(m.collection(colLits).actives);

  /// F11 : passe un lit en type [type] (`hospitalisation` ou `observation`). Refusé tant qu'il est occupé (refus nommé, rien n'est écrit) ; rend `null` si c'est fait.
  static String? changerTypeLit(Magasin m, String libelle, String type) {
    final l = m.collection(colLits).actives.where((x) => '${x['code']}' == libelle).firstOrNull;
    if (l == null) return null;
    final refus = hosRefusChangerTypeLit(l, _admissions(m), m.collection('observations').actives);
    if (refus != null) return '${refus.code} : ${refus.motif} ${refus.geste}';
    m.collection(colLits).mettreAJour(l['id'], {hosChampTypeLit: type});
    return null;
  }

  /// Les admissions EN COURS, lues comme des fiches d'hospitalisation (un lit est occupé tant qu'une admission en cours le porte).
  static List<HosFiche> _admissions(Magasin m) => m.collection('admissions').actives;

  /// Qui occupe ce lit ? `null` : libre.
  static HosFiche? occupant(Magasin m, String lit) => hosLitOccupePar(lit, _admissions(m));

  static Fiche? chambre(Magasin m, String code) => m.collection(colChambres).actives.where((c) => '${c['code']}' == code).firstOrNull;

  /// Le code d'une chambre est unique, archivées comprises : un code archivé ne se réattribue pas (les admissions passées le citent).
  static bool codeLibre(Magasin m, String code) => !m.collection(colChambres).toutes.any((c) => '${c['code']}'.toLowerCase() == code.trim().toLowerCase());

  /// Crée une chambre et ses lits. Rend `null` si c'est fait, sinon le refus (en français, avec le geste).
  static String? creerChambre(Magasin m, {required String code, required String aile, required String type, required int lits}) {
    final c = code.trim();
    if (c.isEmpty) return 'Le code de la chambre est obligatoire. Saisir un code court, par exemple « E1 ».';
    if (!codeLibre(m, c)) return 'Le code « $c » existe déjà (ou a existé : il ne se réattribue pas). Choisir un autre code.';
    if (lits < 1 || lits > 20) return 'Une chambre compte de 1 à 20 lits. Corriger le nombre de lits.';
    final cols = m.collection(colChambres);
    final ordre = cols.toutes.fold<int>(0, (n, f) => _ordre(f) < (1 << 20) && _ordre(f) > n ? _ordre(f) : n) + 1;
    cols.inserer({'id': _idChambre(c), 'statut': 'actif', 'code': c, 'type': type, 'aile': aile.trim(), 'ordre': ordre}, prefixe: 'CH');
    for (var i = 1; i <= lits; i++) {
      _insererLit(m, c, i);
    }
    return null;
  }

  static void _insererLit(Magasin m, String chambre, int rang) {
    final libelle = libelleLit(chambre, rang);
    final existant = m.collection(colLits).toutes.where((l) => '${l['code']}' == libelle).firstOrNull;
    if (existant != null) {
      // Un lit archivé du même libellé est RESTAURÉ plutôt que doublé.
      if (CollectionMagasin.estArchivee(existant)) m.collection(colLits).restaurer(existant['id']);
      return;
    }
    m.collection(colLits).inserer({'id': _idLit(libelle), 'statut': 'actif', 'chambre': chambre, 'code': libelle, 'ordre': rang}, prefixe: 'LIT');
  }

  /// Change l'aile (service) et la catégorie d'une chambre ; le code ne change pas (les admissions le citent).
  static void modifierChambre(Magasin m, String code, {required String aile, required String type}) {
    final c = chambre(m, code);
    if (c == null) return;
    m.collection(colChambres).mettreAJour(c['id'], {'aile': aile.trim(), 'type': type});
  }

  /// Ajoute un lit à la chambre : le numéro suivant libre (`A1 LIT3`). Rend le libellé du lit créé.
  static String ajouterLit(Magasin m, String code) {
    final lits = m.collection(colLits).toutes.where((l) => '${l['chambre']}' == code).toList();
    var rang = 1;
    final pris = {for (final l in lits) '${l['code']}'};
    while (pris.contains(libelleLit(code, rang)) && !CollectionMagasin.estArchivee(lits.firstWhere((l) => '${l['code']}' == libelleLit(code, rang)))) {
      rang++;
    }
    _insererLit(m, code, rang);
    return libelleLit(code, rang);
  }

  /// Archive un lit. Refusé tant qu'un patient l'occupe. Rend `null` si c'est fait, sinon le refus.
  static String? archiverLit(Magasin m, String libelle) {
    final occ = occupant(m, libelle);
    if (occ != null) return 'Le lit « $libelle » est occupé par ${occ['patient'] ?? 'un patient'}. Archiver le lit après la sortie du patient ou son transfert vers un autre lit.';
    final l = m.collection(colLits).actives.where((l) => '${l['code']}' == libelle).firstOrNull;
    if (l == null) return null;
    m.collection(colLits).archiver(l['id']);
    return null;
  }

  /// Archive une chambre et ses lits. Refusé tant qu'un de ses lits est occupé. Rend `null` si c'est fait, sinon le refus.
  static String? archiverChambre(Magasin m, String code) {
    final c = chambre(m, code);
    if (c == null) return null;
    final lits = m.collection(colLits).actives.where((l) => '${l['chambre']}' == code).toList();
    for (final l in lits) {
      final occ = occupant(m, '${l['code']}');
      if (occ != null) return 'La chambre « $code » ne s’archive pas : le lit « ${l['code']} » est occupé par ${occ['patient'] ?? 'un patient'}. Attendre la sortie du patient ou le transférer.';
    }
    for (final l in lits) {
      m.collection(colLits).archiver(l['id']);
    }
    m.collection(colChambres).archiver(c['id']);
    return null;
  }
}
