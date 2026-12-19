import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as dom show affecter, cloturer, ouvrirInterim, muter, promouvoir, archiverAffectation;

import 'magasin.dart';

/// LES AFFECTATIONS DE POSTE AU MAGASIN DU POSTE (module RH, lot 3, Direction, 24/11/2026). Les règles sont celles du domaine (`affectation_poste.dart`, `reprise_rh.dart`) : ce service ne fait
/// que lire le magasin, appeler la fonction pure et écrire ce qu'elle rend. Une affectation ne se supprime ni ne se réécrit : clôturer, archiver, muter, promouvoir AJOUTENT des versions (RG-14).
/// Chaque écriture est journalisée avec l'ancienne et la nouvelle valeur (RG-12) ; un geste sans le droit est refusé en le nommant (`GESTE_RESERVE`), avant toute écriture.

/// Les affectations du magasin, toutes versions (celles que la mise en production a archivées avec le jeu de démonstration n'y sont plus).
List<Affectation> affectationsDuMagasin(Magasin m) => <Affectation?>[
      for (final f in m.collection(colAffectations).toutes)
        if (!CollectionMagasin.archiveeParLeJeu(f)) Affectation.depuisJson(f),
    ].whereType<Affectation>().toList();

/// La date ISO d'un jour.
String isoJour(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Ce que les règles savent du monde : les postes de l'organigramme, les agents ACTIFS, les affectations, et le réglage daté `rh.effectifCibleBloquant` (défaut : non).
ContexteRh contexteAffectations(Magasin m, {DateTime? date}) => ContexteRh(
      postes: [for (final p in m.collection('postes').toutes) posteRhDepuisFiche(p)],
      agents: {for (final e in m.collection('personnel').actives) '${e['id']}'},
      existantes: affectationsDuMagasin(m),
      effectifCibleBloquant: reglageBooleenA(m.collection(parCollectionParametres).toutes, cleRhEffectifCibleBloquant, isoJour(date ?? m.horloge())),
    );

/// L'intitulé d'un poste de l'organigramme (son identifiant s'il n'y figure plus).
String intitulePosteDuMagasin(Magasin m, String posteId) {
  final p = m.collection('postes').parId(posteId);
  return p == null ? posteId : intitulePoste(p);
}

/// LE POSTE AFFICHÉ au dossier d'un agent : lu des affectations en cours (le principal d'abord), sinon le texte du dossier.
PosteAffiche posteAfficheDuMagasin(Magasin m, Map<String, Object?> agent, DateTime date) =>
    posteAfficheAgent(affectationsDuMagasin(m), '${agent['id']}', date, posteDossier: '${agent['poste'] ?? ''}');

/// Le texte du champ « Poste » d'un agent : les postes de ses affectations en cours ; sans affectation, le texte du dossier suivi de « (hors affectation) ».
String textePosteAffiche(Magasin m, Map<String, Object?> agent, DateTime date) {
  final p = posteAfficheDuMagasin(m, agent, date);
  final t = p.texte((id) => intitulePosteDuMagasin(m, id));
  if (!p.horsAffectation) return t;
  return t.trim().isEmpty ? '' : '$t (hors affectation)';
}

/// Le résultat d'un geste : refusé (nommé) ou écrit, avec les signalements non bloquants (effectif cible atteint).
class ResultatAffectationPoste {
  const ResultatAffectationPoste({this.refus, this.ecrites = const [], this.signalements = const []});
  final RefusAffectation? refus;
  final List<Affectation> ecrites;
  final List<RefusAffectation> signalements;
  bool get ok => refus == null;
}

/// Le service des affectations d'UN magasin.
class AffectationsPoste {
  AffectationsPoste(this.m);
  final Magasin m;

  CollectionMagasin get _col => m.collection(colAffectations);

  /// Les versions COURANTES (une par lignée), archivées comprises (elles restent lisibles).
  List<Affectation> courantes() => versionsCourantes(affectationsDuMagasin(m));

  Affectation? courante(String lignee) => courantes().where((a) => a.lignee == lignee).firstOrNull;

  /// L'identifiant d'une NOUVELLE lignée (module RH, lot 6, 24/11/2026) : l'identité de son CONTENU (agent + poste + début + type, `rhIdAffectationContenu`), la même sur tous les postes : la
  /// même affectation saisie sur deux postes hors ligne ne fait qu'UNE fiche à la mère. Déjà pris ici (une lignée archivée de même contenu) : l'identifiant préfixé par l'étiquette du poste.
  String idLignee({required String agentId, required String posteId, required DateTime debut, required TypeAffectation type}) {
    final id = rhIdAffectationContenu(agentId, posteId, isoJour(debut), type.name);
    return _col.parId(id) == null ? id : nouvelId();
  }

  /// Un identifiant neuf préfixé par l'étiquette du poste (`F1-AFP00003`) : deux postes hors ligne ne forment jamais la même lignée.
  String nouvelId() {
    final poste = m.etiquettePoste;
    final ids = {for (final f in _col.toutes) '${f['id']}'};
    var n = ids.length + 1;
    String id() => '${poste.isEmpty ? '' : '$poste-'}$prefixeAffectation${n.toString().padLeft(5, '0')}';
    while (ids.contains(id())) {
      n++;
    }
    return id();
  }

  static const RefusAffectation _gesteAffecter = RefusAffectation('GESTE_RESERVE', 'Affecter un agent à un poste est réservé aux rôles qui détiennent ce droit.', 'Demander à la Direction le geste « $gesteRhAffecterPoste ».');
  static const RefusAffectation _gesteCloturer = RefusAffectation('GESTE_RESERVE', 'Clôturer ou archiver une affectation est réservé aux rôles qui détiennent ce droit.', 'Demander à la Direction le geste « $gesteRhCloturerAffectation ».');

  ResultatAffectationPoste _ecrire(ResultatAffectation r, String action, {Affectation? avant}) {
    if (!r.accepte) return ResultatAffectationPoste(refus: r.refus);
    for (final a in r.ecrites) {
      final fiche = {for (final e in a.toJson().entries) if (e.value != null) e.key: e.value};
      try {
        _col.inserer(fiche, prefixe: prefixeAffectation);
      } on EcritureRefusee catch (e) {
        final i = e.motif.indexOf(' : ');
        return ResultatAffectationPoste(refus: RefusAffectation(i > 0 ? e.motif.substring(0, i) : 'ECRITURE_REFUSEE', e.motif, 'Corriger la saisie.'));
      }
      final ancienne = a.version > 1 ? (avant?.lignee == a.lignee ? avant : null) : null;
      m.journaliser(action, 'M10', 'Affectation', a.lignee, ancienne?.toJson(), fiche);
    }
    return ResultatAffectationPoste(ecrites: r.ecrites, signalements: r.signalements);
  }

  /// AFFECTER (tous types, y compris un intérim) : une nouvelle lignée.
  ResultatAffectationPoste affecter({
    required bool peut,
    required String agentId,
    required String posteId,
    required TypeAffectation type,
    required DateTime debut,
    required String motif,
    required String auteur,
    DateTime? fin,
    String piece = '',
    String? serviceId,
  }) {
    if (!peut) return const ResultatAffectationPoste(refus: _gesteAffecter);
    final service = serviceId ?? '${m.collection('personnel').parId(agentId)?['service'] ?? ''}';
    final a = Affectation(
        id: idLignee(agentId: agentId, posteId: posteId, debut: debut, type: type),
        agentId: agentId,
        posteId: posteId,
        serviceId: service,
        debut: DateTime.utc(debut.year, debut.month, debut.day),
        fin: fin == null ? null : DateTime.utc(fin.year, fin.month, fin.day),
        type: type,
        motif: motif.trim(),
        auteur: auteur,
        piece: piece.trim(),
        creeLe: m.horloge());
    final ctx = contexteAffectations(m, date: debut);
    final r = type == TypeAffectation.interim ? dom.ouvrirInterim(a, ctx) : dom.affecter(a, ctx);
    return _ecrire(r, type == TypeAffectation.interim ? 'Intérim ouvert' : 'Affectation');
  }

  /// CLÔTURER une affectation (date de fin, motif obligatoire) : la version suivante de sa lignée.
  ResultatAffectationPoste cloturer({required bool peut, required String lignee, required DateTime fin, required String motif, required String auteur}) {
    if (!peut) return const ResultatAffectationPoste(refus: _gesteCloturer);
    final a = courante(lignee);
    if (a == null) return const ResultatAffectationPoste(refus: RefusAffectation('AFFECTATION_INTROUVABLE', 'Cette affectation n’existe pas.', 'Choisir une affectation du registre.'));
    return _ecrire(dom.cloturer(a, fin, motif, auteur, creeLe: m.horloge()), 'Clôture d’affectation', avant: a);
  }

  /// ARCHIVER une affectation saisie par erreur (RG-14) : une version archivée, lisible, qui ne compte plus.
  ResultatAffectationPoste archiver({required bool peut, required String lignee, required String motif, required String auteur}) {
    if (!peut) return const ResultatAffectationPoste(refus: _gesteCloturer);
    final a = courante(lignee);
    if (a == null) return const ResultatAffectationPoste(refus: RefusAffectation('AFFECTATION_INTROUVABLE', 'Cette affectation n’existe pas.', 'Choisir une affectation du registre.'));
    return _ecrire(dom.archiverAffectation(a, motif, auteur, creeLe: m.horloge()), 'Archivage d’affectation', avant: a);
  }

  /// MUTER ou PROMOUVOIR : clôture à la veille de la date d'effet et ouverture du nouveau poste, d'un seul geste (rien n'est écrit si l'un des deux est refusé). Exige les DEUX gestes.
  ResultatAffectationPoste changer({
    required bool peutAffecter,
    required bool peutCloturer,
    required String lignee,
    required TypeAffectation type,
    required String posteId,
    required DateTime dateEffet,
    required String motif,
    required String auteur,
    String piece = '',
  }) {
    if (!peutAffecter) return const ResultatAffectationPoste(refus: _gesteAffecter);
    if (!peutCloturer) return const ResultatAffectationPoste(refus: _gesteCloturer);
    final a = courante(lignee);
    if (a == null) return const ResultatAffectationPoste(refus: RefusAffectation('AFFECTATION_INTROUVABLE', 'Cette affectation n’existe pas.', 'Choisir une affectation du registre.'));
    final ctx = contexteAffectations(m, date: dateEffet);
    final service = '${m.collection('personnel').parId(a.agentId)?['service'] ?? a.serviceId}';
    final r = type == TypeAffectation.promotion
        ? dom.promouvoir(a, posteId, service, dateEffet, motif, auteur, ctx,
            idNouvelle: idLignee(agentId: a.agentId, posteId: posteId, debut: dateEffet, type: TypeAffectation.promotion), piece: piece, creeLe: m.horloge())
        : dom.muter(a, posteId, service, dateEffet, motif, auteur, ctx,
            idNouvelle: idLignee(agentId: a.agentId, posteId: posteId, debut: dateEffet, type: TypeAffectation.mutation), piece: piece, creeLe: m.horloge());
    return _ecrire(r, type == TypeAffectation.promotion ? 'Promotion' : 'Mutation', avant: a);
  }
}
