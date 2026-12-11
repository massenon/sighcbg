part of 'ast_executeurs.dart';

// ----------------------------------------------------------------------------------------------------------------------------------------------------
// Intentions I42 à I55 (décision de l'utilisateur du 10/12/2026) : maternité, soins et urgences, laboratoire, bloc, imagerie, banque de sang, pharmacie et achats.
// Mêmes règles que les autres exécuteurs : chaque registre n'est lu que si l'agent voit SON écran (un écran ajouté : le sien ou son modèle), la catégorie sensible de ce
// qu'on compte est exigée, la réponse ne rend que des COMPTES et des références (jamais un nom de patient ni un contenu clinique), rien n'est écrit, rien n'est deviné :
// un registre vide se dit, un réglage illisible rend « non calculable ».
// ----------------------------------------------------------------------------------------------------------------------------------------------------

/// Une catégorie sensible exigée : sans elle, ni compte ni référence (refus nommé, la catégorie dite).
ReponseAst? _restreint(ContexteAst cx, String id, String titre, String categorie, String quoi) => cx.sensible(categorie)
    ? null
    : ReponseAst(
        statut: 'refus', code: 'LECTURE_NON_AUTORISEE', intention: id, titre: titre,
        lignes: ['${mentionReservee(categorie)} : votre profil ne lit pas $quoi.', 'Geste : ${refusAst['LECTURE_NON_AUTORISEE']!.geste}.'],
        geste: refusAst['LECTURE_NON_AUTORISEE']!.geste);

/// La période dite, sinon AUJOURD'HUI : soins, urgences, transmissions.
({String debut, String fin, String libelle}) _plageJour(ReconnaissanceAst r, ContexteAst cx) {
  final p = _periodeDe(r);
  if (p != null && p['debut'] != null && p['type'] != 'anciennete_jours') return _plage(p, cx, joursParDefaut: 0);
  return (debut: cx.jour, fin: cx.jour, libelle: 'aujourd’hui (${_d(cx.jour)})');
}

/// Un réglage entier de la clinique à la date du jour, ou `null` s'il ne se lit pas (la réponse dit alors « non calculable », jamais un délai deviné).
int? _reglageEntier(ContexteAst cx, String cle) {
  try {
    return seuilEntierA(cx.col('parametres'), cle, cx.jour);
  } catch (_) {
    return null;
  }
}

/// Compte par clé, dans l'ordre d'une liste de référence (code, libellé), puis les codes inconnus.
List<List<String>> _parCode(Iterable<String> codes, List<({String code, String libelle})> ref) {
  final n = <String, int>{};
  for (final c in codes) {
    n[c] = (n[c] ?? 0) + 1;
  }
  return [
    for (final r in ref) if ((n[r.code] ?? 0) > 0) [r.libelle, '${n[r.code]}'],
    for (final e in n.entries) if (!ref.any((r) => r.code == e.key)) [e.key.isEmpty ? 'Non renseigné' : e.key, '${e.value}'],
  ];
}

/// La réponse d'un tableau de comptes : refus nommé si aucun registre n'est lisible, sinon les comptes et ce qui n'a pas été lu.
ReponseAst _comptes(ContexteAst cx, String id, String titre, List<List<String>> rows, List<SourceAst> src, List<String> non, List<String> lignes, {List<String> colonnes = const ['Registre', 'Nombre']}) {
  if (src.isEmpty) return _refusLecture(id, 'Aucun de ces registres n’est dans votre périmètre', [_nonLu(non, cx)]);
  return _rep(id, titre, [...lignes, if (non.isNotEmpty) _nonLu(non, cx)], src, tableau: TableauAst(colonnes, rows));
}

const String _sansNom = 'Des comptes seulement : aucun nom de patient ni contenu clinique n’est recopié ; le détail se lit à chaque registre, sous vos droits.';

// --- I42 : grossesses et CPN ---------------------------------------------------------------------------------------------------------------------

ReponseAst _i42(ContexteAst cx, ReconnaissanceAst r, String q) {
  final restreint = _restreintObstetrique(cx, 'I42', 'Grossesses et CPN : information restreinte');
  if (restreint != null) return restreint;
  final pl = _plageMois(r, cx);
  final src = <SourceAst>[], rows = <List<String>>[], non = <String>[], lignes = <String>[_sansNom];
  if (cx.peutVoirEcran('m4-dossier-obstetrical')) {
    src.add(const SourceAst('m4-dossier-obstetrical', 'dossiersObstetricaux'));
    final d = cx.col('dossiersObstetricaux');
    rows.add(['Dossiers obstétricaux en cours (ni clos ni interrompus)', '${d.where(matDossierActif).length}']);
    rows.add(['Dossiers ouverts, ${pl.libelle}', '${d.where((x) => _dans(x['dateEntree'], pl.debut, pl.fin)).length}']);
  } else {
    non.add('m4-dossier-obstetrical');
  }
  if (cx.peutVoirEcran('m4-cpn')) {
    src.add(const SourceAst('m4-cpn', 'grossesses'));
    final g = cx.col('grossesses');
    var visites = 0;
    final vues = <String>{};
    for (final x in g) {
      for (final v in (x['visites'] as List? ?? const [])) {
        if (v is Map && _dans(v['date'], pl.debut, pl.fin)) {
          visites++;
          vues.add('${x['id']}');
        }
      }
    }
    rows.add(['CPN réalisées, ${pl.libelle}', '$visites']);
    rows.add(['Grossesses vues en CPN sur la période', '${vues.length}']);
    rows.add(['Grossesses à risque (GAR) au registre des CPN', '${g.where((x) => x['gar'] == true).length}']);
    // « Perdue de vue » : la règle de l'écran de la maternité (suivis ouverts, dernière CPN, délai réglé), lue seulement si l'agent voit cet écran.
    if (cx.peutVoirEcran('m4-maternite')) {
      src.add(const SourceAst('m4-maternite', 'suiviMaternite'));
      final cpns = [
        for (final x in g) ...[
          {'patientId': x['patientId'], 'date': x['date']},
          for (final v in (x['visites'] as List? ?? const [])) if (v is Map) {'patientId': x['patientId'], 'date': v['date']},
        ]
      ];
      final suivis = [for (final s in cx.col('suiviMaternite')) {...s, 'dateOuverture': s['dateOuverture'] ?? s['_creeLe'] ?? s['date']}];
      final delai = matDelaiPerdueDeVue(reglageTexteA(cx.col('parametres'), cleMatDelaiPerdueDeVue, cx.jour));
      final perdues = matPerduesDeVue(suivis, cpns, aujourdhui: cx.maintenant, delaiJours: delai);
      rows.add(['Perdues de vue (aucune visite depuis $delai jours, sans relance)', '${perdues.length}']);
    }
  } else {
    non.add('m4-cpn');
  }
  return _comptes(cx, 'I42', 'Grossesses et CPN, ${pl.libelle}', rows, src, non, lignes);
}

// --- I43 : accouchements et partogrammes ---------------------------------------------------------------------------------------------------------

ReponseAst _i43(ContexteAst cx, ReconnaissanceAst r, String q) {
  final restreint = _restreintObstetrique(cx, 'I43', 'Accouchements et partogrammes : information restreinte');
  if (restreint != null) return restreint;
  final pl = _plageMois(r, cx);
  final src = <SourceAst>[], rows = <List<String>>[], non = <String>[], lignes = <String>[_sansNom];
  if (cx.peutVoirEcran('m4-accouchements')) {
    src.add(const SourceAst('m4-accouchements', 'accouchements'));
    final l = [for (final a in cx.col('accouchements')) if (_dans(a['dateHeure'], pl.debut, pl.fin)) a];
    rows.add(['Accouchements, ${pl.libelle}', '${l.length}']);
    final types = <String, int>{};
    for (final a in l) {
      final t = '${a['type'] ?? ''}'.trim().isEmpty ? 'Type non renseigné' : '${a['type']}';
      types[t] = (types[t] ?? 0) + 1;
    }
    for (final e in types.entries) {
      rows.add(['  dont ${e.key}', '${e.value}']);
    }
    final defav = l.where((a) => a['issue'] == 'Défavorable').length;
    if (defav > 0) rows.add(['  dont issue défavorable', '$defav']);
  } else {
    non.add('m4-accouchements');
  }
  if (cx.peutVoirEcran('m4-partogramme') || cx.peutVoirEcran('m4-salle-naissance')) {
    src.add(SourceAst(cx.peutVoirEcran('m4-salle-naissance') ? 'm4-salle-naissance' : 'm4-partogramme', 'partogrammes'));
    final ouverts = [for (final p in cx.col('partogrammes')) if (matPartogrammeOuvert(p)) p]..sort((a, b) => '${a['debut']}'.compareTo('${b['debut']}'));
    rows.add(['Partogrammes ouverts (femmes en travail)', '${ouverts.length}']);
    if (ouverts.isNotEmpty) lignes.add('Partogrammes ouverts : ${[for (final p in ouverts.take(8)) '${p['reference'] ?? '—'} (depuis le ${_d(p['debut'])})'].join(' ; ')}.');
  } else {
    non.add('m4-partogramme');
  }
  return _comptes(cx, 'I43', 'Accouchements et partogrammes, ${pl.libelle}', rows, src, non, lignes);
}

// --- I44 : registre PTME (confidentiel) ----------------------------------------------------------------------------------------------------------

ReponseAst _i44(ContexteAst cx, ReconnaissanceAst r, String q) {
  final restreint = _restreint(cx, 'I44', 'Registre PTME : vous n’avez pas le droit de lire cette information', 'ptme_vih', 'le statut VIH ni le suivi PTME');
  if (restreint != null) return restreint;
  final pl = _plageMois(r, cx);
  const src = [SourceAst('m4-ptme', 'ptme')];
  final toutes = cx.col('ptme');
  final l = [for (final x in toutes) if (_dans(x['date'], pl.debut, pl.fin)) x];
  const confid = 'Registre confidentiel : ni nom, ni code confidentiel, ni statut VIH, ni résultat ne sont recopiés ici ; ils se lisent à l’écran du registre PTME, sous vos droits.';
  if (l.isEmpty) return _vide('I44', 'Aucune fiche PTME enregistrée sur ${pl.libelle}', ['Le registre ne porte aucune fiche à ces dates ($confid)'], src);
  return _rep('I44', '${l.length} fiche(s) au registre PTME, ${pl.libelle}', [confid, '${toutes.length} fiche(s) au registre en tout.'], src,
      tableau: TableauAst(['Catégorie', 'Fiches'], [
        ['Nouvelles (N)', '${l.where((x) => x['categorie'] == 'N').length}'],
        ['Anciennes (A)', '${l.where((x) => x['categorie'] == 'A').length}'],
        if (l.any((x) => x['categorie'] != 'N' && x['categorie'] != 'A')) ['Catégorie non renseignée', '${l.where((x) => x['categorie'] != 'N' && x['categorie'] != 'A').length}'],
      ]));
}

// --- I45 : planification familiale, SONU, décès --------------------------------------------------------------------------------------------------

ReponseAst _i45(ContexteAst cx, ReconnaissanceAst r, String q) {
  final restreint = _restreintObstetrique(cx, 'I45', 'Planification familiale, SONU et décès : information restreinte');
  if (restreint != null) return restreint;
  final pl = _plageMois(r, cx);
  final src = <SourceAst>[], rows = <List<String>>[], non = <String>[], lignes = <String>[_sansNom];
  if (cx.peutVoirEcran('m4-planification')) {
    src.add(const SourceAst('m4-planification', 'planificationFamiliale'));
    final l = [for (final x in cx.col('planificationFamiliale')) if (_dans(x['date'], pl.debut, pl.fin)) x];
    rows.add(['Actes de planification familiale', '${l.length}']);
    rows.add(['  dont nouvelles acceptantes', '${l.where((x) => x['acceptante'] == 'A').length}']);
  } else {
    non.add('m4-planification');
  }
  if (cx.peutVoirEcran('m4-sonu')) {
    src.add(const SourceAst('m4-sonu', 'registreSONU'));
    final l = [for (final x in cx.col('registreSONU')) if (_dans(x['dateHeure'], pl.debut, pl.fin)) x];
    rows.add(['Cas SONU', '${l.length}']);
    for (final e in ['Référée', 'Décédée']) {
      final n = l.where((x) => x['evolution'] == e).length;
      if (n > 0) rows.add(['  dont évolution « $e »', '$n']);
    }
    final ac = cx.col('registreSONU').where((x) => x['aCompleter'] == true).length;
    if (ac > 0) lignes.add('$ac fiche(s) SONU préremplie(s) depuis un accouchement restent à compléter.');
  } else {
    non.add('m4-sonu');
  }
  if (cx.peutVoirEcran('m4-deces')) {
    src.add(const SourceAst('m4-deces', 'deces'));
    final l = [for (final x in cx.col('deces')) if (_dans(x['dateHeure'], pl.debut, pl.fin)) x];
    rows.add(['Décès enregistrés', '${l.length}']);
    for (final row in _parCode([for (final x in l) '${x['categorie'] ?? ''}'], matCategoriesDeces)) {
      rows.add(['  ${row[0]}', row[1]]);
    }
    final aAuditer = cx.col('deces').where((x) => x['auditSdmr'] == 'a_auditer').length;
    if (aAuditer > 0) lignes.add('$aAuditer décès restent à auditer (SDMR).');
  } else {
    non.add('m4-deces');
  }
  return _comptes(cx, 'I45', 'Planification familiale, SONU et décès, ${pl.libelle}', rows, src, non, lignes);
}

// --- I46 : soins infirmiers ----------------------------------------------------------------------------------------------------------------------

ReponseAst _i46(ContexteAst cx, ReconnaissanceAst r, String q) {
  final restreint = _restreint(cx, 'I46', 'Soins infirmiers : information restreinte', 'hospitalisation_soins', 'les données d’hospitalisation et de surveillance');
  if (restreint != null) return restreint;
  final pl = _plageJour(r, cx);
  final src = <SourceAst>[], rows = <List<String>>[], non = <String>[], lignes = <String>[_sansNom];
  if (_voitAjoute(cx, 'm3-transmissions', 'm3-surveillance')) {
    src.add(_srcAjoute(cx, 'm3-transmissions', 'm3-surveillance', 'transmissionsInfirmieres'));
    final l = [for (final x in cx.col('transmissionsInfirmieres')) if (_dans(x['dateHeure'], pl.debut, pl.fin)) x];
    rows.add(['Transmissions écrites', '${l.length}']);
    rows.add(['  dont à valider', '${l.where((x) => x['validee'] != true).length}']);
  } else {
    non.add('m3-transmissions');
  }
  if (_voitAjoute(cx, 'm3-evaluations-infirmieres', 'm3-surveillance')) {
    src.add(_srcAjoute(cx, 'm3-evaluations-infirmieres', 'm3-surveillance', 'evaluationsInfirmieres'));
    final toutes = cx.col('evaluationsInfirmieres');
    rows.add(['Évaluations (douleur, escarres, chute)', '${toutes.where((x) => _dans(x['dateHeure'], pl.debut, pl.fin)).length}']);
    final heures = _reglageEntier(cx, cleHosReevaluationHeures);
    if (heures == null) {
      lignes.add('Réévaluations en retard : non calculable (délai de réévaluation non lu).');
    } else {
      final enCours = {for (final a in cx.col('admissions')) if (a['statut'] == 'en_cours') '${a['id']}'};
      final retard = hosDernieresEvaluations(toutes)
          .where((e) => hosReevaluationEnRetard(e, maintenant: cx.maintenant, heures: heures, sejourEnCours: enCours.contains('${e['admissionId']}'), derniere: true))
          .length;
      rows.add(['Réévaluations en retard (plus de $heures h, séjours en cours)', '$retard']);
    }
  } else {
    non.add('m3-evaluations-infirmieres');
  }
  if (_voitAjoute(cx, 'm3-bilan-hydrique', 'm3-surveillance')) {
    src.add(_srcAjoute(cx, 'm3-bilan-hydrique', 'm3-surveillance', 'bilansHydriques'));
    final b = cx.col('bilansHydriques');
    rows.add(['Bilans hydriques ouverts', '${b.where((x) => x['clos'] != true).length}']);
  } else {
    non.add('m3-bilan-hydrique');
  }
  if (_voitAjoute(cx, 'm3-transferts-services', 'm3-admissions')) {
    src.add(_srcAjoute(cx, 'm3-transferts-services', 'm3-admissions', 'transfertsServices'));
    final t = cx.col('transfertsServices');
    rows.add(['Transferts entre services en attente (${hosLibelleStatutTransfert('demande').toLowerCase()})', '${t.where((x) => x['etat'] == 'demande').length}']);
    rows.add(['Transferts demandés sur la période', '${t.where((x) => _dans(x['dateHeure'], pl.debut, pl.fin)).length}']);
  } else {
    non.add('m3-transferts-services');
  }
  return _comptes(cx, 'I46', 'Soins infirmiers, ${pl.libelle}', rows, src, non, lignes);
}

// --- I47 : tri et urgences -----------------------------------------------------------------------------------------------------------------------

ReponseAst _i47(ContexteAst cx, ReconnaissanceAst r, String q) {
  final pl = _plageJour(r, cx);
  final src = <SourceAst>[], rows = <List<String>>[], non = <String>[], lignes = <String>['Des comptes seulement : ni nom ni motif ne sont recopiés ici.'];
  if (_voitAjoute(cx, 'm2-tri-arrivee', 'm2-file-attente')) {
    src.add(_srcAjoute(cx, 'm2-tri-arrivee', 'm2-file-attente', 'trisArrivee'));
    final l = [for (final x in cx.col('trisArrivee')) if (_dans(x['dateHeure'], pl.debut, pl.fin)) x];
    rows.add(['Patients triés à l’arrivée', '${l.length}']);
    for (final row in _parCode([for (final x in l) accPrioriteEnVigueur(x)], accPrioritesTri)) {
      rows.add(['  ${row[0]}', row[1]]);
    }
    final attente = cx.col('trisArrivee').where((x) => x['statut'] == 'en_attente').length;
    if (attente > 0) rows.add(['Tris en attente d’orientation (tous jours)', '$attente']);
  } else {
    non.add('m2-tri-arrivee');
  }
  if (_voitAjoute(cx, 'm2-urgences', 'm2-salle-soins')) {
    src.add(_srcAjoute(cx, 'm2-urgences', 'm2-salle-soins', 'passagesUrgences'));
    final tous = cx.col('passagesUrgences');
    final l = [for (final x in tous) if (_dans(x['dateHeure'], pl.debut, pl.fin)) x];
    rows.add(['Passages aux urgences', '${l.length}']);
    for (final row in _parCode([for (final x in l) urgEtat(x)], urgEtats)) {
      rows.add(['  ${row[0]}', row[1]]);
    }
    rows.add(['Présents aux urgences maintenant (sans décision)', '${urgPresents(tous).length}']);
    final duree = urgDureeMoyenne(l);
    lignes.add(duree == null ? 'Durée moyenne d’un passage : non calculable (aucun passage décidé sur la période).' : 'Durée moyenne d’un passage (arrivée → décision) : $duree min.');
  } else {
    non.add('m2-urgences');
  }
  return _comptes(cx, 'I47', 'Tri et urgences, ${pl.libelle}', rows, src, non, lignes);
}

// --- I48 : MDO et maladies chroniques ------------------------------------------------------------------------------------------------------------

ReponseAst _i48(ContexteAst cx, ReconnaissanceAst r, String q) {
  final restreint = _restreint(cx, 'I48', 'Maladies à déclaration et suivis chroniques : information restreinte', 'diagnostic_pathologie', 'les diagnostics ni les pathologies');
  if (restreint != null) return restreint;
  final pl = _plageMois(r, cx);
  final src = <SourceAst>[], rows = <List<String>>[], non = <String>[], lignes = <String>[_sansNom];
  if (_voitAjoute(cx, 'm2-maladies-declaration', 'm2-pathologies')) {
    src.add(_srcAjoute(cx, 'm2-maladies-declaration', 'm2-pathologies', 'declarationsMdo'));
    final tous = cx.col('declarationsMdo');
    final l = [for (final x in tous) if (_dans(x['dateHeure'], pl.debut, pl.fin)) x];
    rows.add(['Déclarations (MDO) de la période', '${l.length}']);
    for (final row in _parCode([for (final x in l) mdoStatut(x)], mdoStatuts)) {
      rows.add(['  ${row[0]}', row[1]]);
    }
    final enSouffrance = tous.where((x) => mdoStatut(x) != mdoTransmise).length;
    if (enSouffrance > 0) lignes.add('$enSouffrance déclaration(s), toutes dates, ne sont pas encore transmises.');
    final parMaladie = <String, int>{};
    for (final x in l) {
      final m = '${x['maladie'] ?? ''}'.trim();
      if (m.isNotEmpty) parMaladie[m] = (parMaladie[m] ?? 0) + 1;
    }
    if (parMaladie.isNotEmpty) lignes.add('Par maladie : ${(parMaladie.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(6).map((e) => '${e.key} (${e.value})').join(' ; ')}.');
  } else {
    non.add('m2-maladies-declaration');
  }
  if (_voitAjoute(cx, 'm2-maladies-chroniques', 'm2-dossiers-consultation')) {
    src.add(_srcAjoute(cx, 'm2-maladies-chroniques', 'm2-dossiers-consultation', 'suivisChroniques'));
    final actifs = [for (final s in cx.col('suivisChroniques')) if (s['etat'] != chrSorti) s];
    rows.add(['Suivis chroniques actifs', '${actifs.length}']);
    final delai = _reglageEntier(cx, cleChrPerduDeVueJours);
    if (delai == null) {
      lignes.add('Perdus de vue : non calculable (délai non lu).');
    } else {
      final consult = cx.col('consultations');
      final perdus = actifs.where((s) => chrPerduDeVue(s, derniereVisite: chrDerniereVisite(s, consult), jour: cx.jour, delaiJours: delai)).length;
      rows.add(['  dont perdus de vue (plus de $delai jours)', '$perdus']);
    }
  } else {
    non.add('m2-maladies-chroniques');
  }
  return _comptes(cx, 'I48', 'Maladies à déclaration et suivis chroniques, ${pl.libelle}', rows, src, non, lignes);
}

// --- I49 : événements indésirables ---------------------------------------------------------------------------------------------------------------

ReponseAst _i49(ContexteAst cx, ReconnaissanceAst r, String q) {
  final pl = _plageMois(r, cx);
  final voit = cx.peutVoirEcran('m13-evenements-indesirables') || cx.peutVoirEcran('m13-evenements') || cx.peutVoirEcran('m3-soins');
  if (!voit) return _refusLecture('I49', 'Le registre des événements indésirables n’est pas dans votre périmètre', [_nonLu(['m13-evenements-indesirables'], cx)]);
  final src = [SourceAst(cx.peutVoirEcran('m13-evenements-indesirables') ? 'm13-evenements-indesirables' : (cx.peutVoirEcran('m13-evenements') ? 'm13-evenements' : 'm3-soins'), 'evenementsIndesirables')];
  final tous = cx.col('evenementsIndesirables');
  final graves = eiGravitesGravesDe(reglageTexteA(cx.col('parametres'), cleEiGravitesGraves, cx.jour));
  final l = [for (final e in tous) if (_dans(e['dateEvenement'] ?? e['dateHeure'], pl.debut, pl.fin)) e];
  final ouverts = tous.where((e) => eiEtat(e) != eiClos).toList();
  final gravesOuverts = ouverts.where((e) => eiEstGrave(e, graves)).length;
  if (tous.isEmpty) return _vide('I49', 'Aucun événement indésirable enregistré', const ['Le registre est vide : ce n’est pas « aucun événement », c’est « aucun n’est déclaré ».'], src);
  return _rep('I49', '${ouverts.length} événement(s) indésirable(s) ouvert(s)', [
    '${l.length} déclaré(s) sur ${pl.libelle}.',
    graves.isEmpty ? 'Aucune gravité n’est réglée comme « grave » : les graves ne se comptent pas.' : '$gravesOuverts grave(s) encore ouvert(s).',
    'Ni déclarant ni description ne sont recopiés ici : ils se lisent au registre.',
  ], src, tableau: TableauAst(['État (tous les ouverts et clos)', 'Nombre'], _parCode([for (final e in tous) eiEtat(e)], eiStatuts)));
}

// --- I50 : contrôle qualité et sous-traitance ----------------------------------------------------------------------------------------------------

ReponseAst _i50(ContexteAst cx, ReconnaissanceAst r, String q) {
  final pl = _plageMois(r, cx);
  final src = <SourceAst>[], rows = <List<String>>[], non = <String>[], lignes = <String>['Aucun résultat de patient n’est recopié ici.'];
  final params = cx.col('parametres');
  if (_voitAjoute(cx, 'm5-controle-qualite', 'm5-resultats')) {
    src.add(_srcAjoute(cx, 'm5-controle-qualite', 'm5-resultats', 'controlesQualiteLabo'));
    final tous = cx.col('controlesQualiteLabo');
    final rejet = cqReglesDe(reglageTexteA(params, cleCqReglesRejet, cx.jour)), alerte = cqReglesDe(reglageTexteA(params, cleCqReglesAlerte, cx.jour));
    final l = [for (final p in tous) if (_dans(p['dateHeure'], pl.debut, pl.fin)) p];
    final statuts = [for (final p in l) cqStatut(p, cqStatutPropose(cqReglesViolees(cqSerie(p, tous)), rejet: rejet, alerte: alerte))];
    rows.add(['Points de contrôle qualité', '${l.length}']);
    for (final row in _parCode(statuts, cqStatuts)) {
      rows.add(['  ${row[0]}', row[1]]);
    }
  } else {
    non.add('m5-controle-qualite');
  }
  if (_voitAjoute(cx, 'm5-sous-traitance', 'm5-resultats')) {
    src.add(_srcAjoute(cx, 'm5-sous-traitance', 'm5-resultats', 'bordereauxSousTraitance'));
    final tous = cx.col('bordereauxSousTraitance');
    rows.add(['Bordereaux de sous-traitance de la période', '${tous.where((b) => _dans(b['dateHeure'], pl.debut, pl.fin)).length}']);
    for (final row in _parCode([for (final b in tous) stEtat(b)], stStatuts)) {
      rows.add(['  ${row[0]} (toutes dates)', row[1]]);
    }
    final delai = _reglageEntier(cx, cleStDelaiJours);
    if (delai == null) {
      lignes.add('Bordereaux en retard : non calculable (délai non lu).');
    } else {
      rows.add(['Résultats attendus en retard (plus de $delai jours)', '${tous.where((b) => stEnRetard(b, jour: cx.jour, delaiJours: delai)).length}']);
    }
  } else {
    non.add('m5-sous-traitance');
  }
  return _comptes(cx, 'I50', 'Contrôle qualité et sous-traitance, ${pl.libelle}', rows, src, non, lignes);
}

// --- I51 : bloc opératoire -----------------------------------------------------------------------------------------------------------------------

ReponseAst _i51(ContexteAst cx, ReconnaissanceAst r, String q) {
  final restreint = _restreint(cx, 'I51', 'Bloc opératoire : information restreinte', 'hospitalisation_soins', 'les données d’hospitalisation et de surveillance');
  if (restreint != null) return restreint;
  final pl = _plageMois(r, cx);
  final src = <SourceAst>[], rows = <List<String>>[], non = <String>[], lignes = <String>['Jamais le texte d’un compte rendu ni un patient : un patient nommé se lit par la vue de son dossier.'];
  if (cx.peutVoirEcran('m3-cpa')) {
    src.add(const SourceAst('m3-cpa', 'cpa'));
    final l = [for (final x in cx.col('cpa')) if (_dans(x['date'], pl.debut, pl.fin)) x];
    rows.add(['Consultations pré-anesthésiques (CPA)', '${l.length}']);
    final par = <String, int>{};
    for (final x in l) {
      final c = '${x['conclusion'] ?? ''}'.trim().isEmpty ? 'Conclusion non renseignée' : '${x['conclusion']}';
      par[c] = (par[c] ?? 0) + 1;
    }
    for (final e in par.entries) {
      rows.add(['  ${e.key}', '${e.value}']);
    }
  } else {
    non.add('m3-cpa');
  }
  if (cx.peutVoirEcran('m3-bloc-cro')) {
    src.add(const SourceAst('m3-bloc-cro', 'crOperatoires'));
    final l = [for (final x in cx.col('crOperatoires')) if (_dans(x['dateOperation'], pl.debut, pl.fin)) x];
    rows.add(['Comptes rendus opératoires', '${l.length}']);
    rows.add(['  dont en rédaction (non validés)', '${l.where((x) => !hosDocumentVerrouille(x)).length}']);
  } else {
    non.add('m3-bloc-cro');
  }
  if (cx.peutVoirEcran('m3-cr-anesthesie')) {
    src.add(const SourceAst('m3-cr-anesthesie', 'crAnesthesie'));
    final l = [for (final x in cx.col('crAnesthesie')) if (_dans(x['dateOperation'], pl.debut, pl.fin)) x];
    rows.add(['Comptes rendus d’anesthésie', '${l.length}']);
    final incidents = l.where((x) {
      final t = astNormaliser('${x['incidents'] ?? ''}');
      return t.isNotEmpty && !t.startsWith('aucun');
    }).length;
    rows.add(['  dont avec un incident nommé', '$incidents']);
  } else {
    non.add('m3-cr-anesthesie');
  }
  if (cx.peutVoirEcran('m3-bloc-checklist')) {
    src.add(const SourceAst('m3-bloc-checklist', 'checklistsBloc'));
    final l = [for (final x in cx.col('checklistsBloc')) if (_dans(x['dateHeure'], pl.debut, pl.fin)) x];
    final incompletes = l.where((x) => x['coches'] is num && x['total'] is num && (x['coches'] as num) < (x['total'] as num)).length;
    final illisibles = l.where((x) => x['coches'] is! num || x['total'] is! num).length;
    rows.add(['Check-lists du bloc', '${l.length}']);
    rows.add(['  dont incomplètes', '$incompletes']);
    if (illisibles > 0) lignes.add('$illisibles check-list(s) sans compte de cases : non calculable pour elles.');
  } else {
    non.add('m3-bloc-checklist');
  }
  return _comptes(cx, 'I51', 'Bloc opératoire, ${pl.libelle}', rows, src, non, lignes);
}

// --- I52 : comptes rendus d'imagerie et clichés --------------------------------------------------------------------------------------------------

ReponseAst _i52(ContexteAst cx, ReconnaissanceAst r, String q) {
  final restreint = _restreint(cx, 'I52', 'Comptes rendus d’imagerie : information restreinte', 'resultats_analyses', 'les résultats ni les comptes rendus d’imagerie');
  if (restreint != null) return restreint;
  final pl = _plageMois(r, cx);
  final src = <SourceAst>[], rows = <List<String>>[], non = <String>[], lignes = <String>['Ni conclusion ni patient ne sont recopiés ici : ils se lisent à l’écran.'];
  if (cx.peutVoirEcran('m2-comptes-rendus-imagerie') || cx.peutVoirEcran('m2-imagerie') || cx.peutVoirEcran('m2-imagerie-cr')) {
    src.add(SourceAst(cx.peutVoirEcran('m2-comptes-rendus-imagerie') ? 'm2-comptes-rendus-imagerie' : (cx.peutVoirEcran('m2-imagerie-cr') ? 'm2-imagerie-cr' : 'm2-imagerie'), 'resultatsImagerie'));
    final tous = cx.col('resultatsImagerie');
    final l = [for (final x in tous) if (_dans(x['date'], pl.debut, pl.fin)) x];
    rows.add(['Comptes rendus de la période', '${l.length}']);
    const etats = [
      (code: 'en_redaction', libelle: 'En rédaction'), (code: 'a_signer', libelle: 'À signer'), (code: 'signe', libelle: 'Signés'),
      (code: 'rendu', libelle: 'Rendus (sans signature)'), (code: 'remis', libelle: 'Remis'),
    ];
    for (final row in _parCode([for (final x in l) crEtat(x)], etats)) {
      rows.add(['  ${row[0]}', row[1]]);
    }
    final aSigner = tous.where((x) => crEtat(x) == 'a_signer').length;
    if (aSigner > 0) lignes.add('$aSigner compte(s) rendu(s), toutes dates, attendent une signature.');
  } else {
    non.add('m2-comptes-rendus-imagerie');
  }
  if (cx.peutVoirEcran('m2-echographie-galerie')) {
    src.add(const SourceAst('m2-echographie-galerie', 'clichesImagerie'));
    final l = [for (final x in cx.col('clichesImagerie')) if (_dans(x['date'], pl.debut, pl.fin)) x];
    rows.add(['Clichés déposés', '${l.length}']);
    rows.add(['  dont rattachés à un compte rendu', '${l.where((x) => '${x['crReference'] ?? ''}'.trim().isNotEmpty).length}']);
  } else {
    non.add('m2-echographie-galerie');
  }
  return _comptes(cx, 'I52', 'Imagerie : comptes rendus et clichés, ${pl.libelle}', rows, src, non, lignes);
}

// --- I53 : banque de sang ------------------------------------------------------------------------------------------------------------------------

ReponseAst _i53(ContexteAst cx, ReconnaissanceAst r, String q) {
  final pl = _plageMois(r, cx);
  final src = <SourceAst>[], rows = <List<String>>[], non = <String>[], lignes = <String>['Ni nom, ni patient, ni résultat de sérologie ne sont recopiés ici.'];
  final serologies = cx.sensible('groupe_serologies');
  if (cx.peutVoirEcran('m5-banque-sang')) {
    src.add(const SourceAst('m5-banque-sang', 'poches'));
    final poches = cx.col('poches');
    final k = sangKpisBanque(poches);
    rows.add(['Poches en stock', '${k.enStock}']);
    rows.add(['Poches disponibles', '${k.disponibles}']);
    rows.add(['Péremption proche (état « alerte »)', '${k.alerte}']);
    rows.add(['Périmées à détruire (état « périmé »)', '${k.perimees}']);
    final procheParDate = poches.where((p) => sangPocheDisponible(p) && sangPeremptionProche(p, cx.jour, sangResteOrange)).length;
    final perimeesParDate = poches.where((p) => sangPocheDisponible(p) && sangPerimeeLe(p, cx.jour)).length;
    lignes.add('Par la date : $procheParDate poche(s) disponible(s) périme(nt) dans les $sangResteOrange jours ; $perimeesParDate poche(s) encore marquée(s) disponible(s) ont dépassé leur date.');
    lignes.add('Disponibles par groupe : ${sangGroupes.map((g) => '$g (${sangDisponiblesGroupe(poches, g)})').join(', ')}.');
  } else {
    non.add('m5-banque-sang');
  }
  if (cx.peutVoirEcran('m5-donneurs')) {
    src.add(const SourceAst('m5-donneurs', 'donneurs'));
    final d = cx.col('donneurs');
    rows.add(['Donneurs au registre', '${d.length}']);
    // La disponibilité dépend de l'éligibilité, donc des sérologies : elle exige la catégorie.
    if (serologies) rows.add(['  dont disponibles pour un don', '${d.where((x) => sangDonneurDisponible(cx.maintenant, x)).length}']);
  } else {
    non.add('m5-donneurs');
  }
  if (cx.peutVoirEcran('m3-transfusion') && serologies) {
    src.add(const SourceAst('m3-transfusion', 'surveillancesTransfusion'));
    final l = [for (final t in cx.col('surveillancesTransfusion')) if (_dans(t['date'], pl.debut, pl.fin)) t];
    rows.add(['Transfusions surveillées, ${pl.libelle}', '${l.length}']);
    rows.add(['  dont avec incident', '${l.where((t) => t['incident'] == true).length}']);
  } else {
    non.add('m3-transfusion');
  }
  if (!serologies) lignes.add('Transfusions et disponibilité des donneurs : ${mentionReservee('groupe_serologies')} (catégorie « groupe sanguin et sérologies »).');
  if (src.isEmpty) {
    return ReponseAst(statut: 'refus', code: 'LECTURE_NON_AUTORISEE', intention: 'I53', titre: 'Vous n’avez pas le droit de lire la banque de sang ni les transfusions',
        lignes: [...lignes.skip(1), _nonLu(non, cx)], geste: refusAst['LECTURE_NON_AUTORISEE']!.geste);
  }
  return _comptes(cx, 'I53', 'Banque de sang et transfusions, ${pl.libelle}', rows, src, non, lignes);
}

// --- I54 : pharmacie -----------------------------------------------------------------------------------------------------------------------------

ReponseAst _i54(ContexteAst cx, ReconnaissanceAst r, String q) {
  final pl = _plageMois(r, cx);
  final src = <SourceAst>[], rows = <List<String>>[], non = <String>[], lignes = <String>['Aucun patient n’est nommé ici.'];
  if (cx.peutVoirEcran('m6-dispensation')) {
    src.add(const SourceAst('m6-dispensation', 'dispensations'));
    final l = [for (final d in cx.col('dispensations')) if (_dans(d['date'], pl.debut, pl.fin)) d];
    rows.add(['Dispensations, ${pl.libelle}', '${l.length}']);
    final montant = l.fold<num>(0, (a, d) => a + nombreOuZero(d['montant']));
    if (l.isNotEmpty) lignes.add('Montant dispensé sur la période : ${money(montant)}.');
    final attente = cx.col('ordonnances').where((o) => etatDispensation(o) == 'en_attente').length;
    rows.add(['Ordonnances ${libelleDispensation('en_attente').toLowerCase()}s (toutes dates)', '$attente']);
  } else {
    non.add('m6-dispensation');
  }
  if (cx.peutVoirEcran('m6-kits-urgence') || cx.peutVoirEcran('m6-pharmacie-interne') || cx.peutVoirEcran('m3-soins')) {
    src.add(SourceAst(cx.peutVoirEcran('m6-kits-urgence') ? 'm6-kits-urgence' : (cx.peutVoirEcran('m6-pharmacie-interne') ? 'm6-pharmacie-interne' : 'm3-soins'), 'kitsUrgence'));
    final kits = cx.col('kitsUrgence');
    rows.add(['Kits d’urgence', '${kits.length}']);
    for (final row in _parCode([for (final k in kits) kitEtat(k)], kitStatuts)) {
      rows.add(['  ${row[0]}', row[1]]);
    }
    final delai = _reglageEntier(cx, cleKitControleJours);
    if (delai == null) {
      lignes.add('Kits en retard de contrôle : non calculable (délai non lu).');
    } else {
      rows.add(['  dont contrôle en retard (plus de $delai jours)', '${kits.where((k) => kitEnRetard(k, jour: cx.jour, delaiJours: delai)).length}']);
    }
  } else {
    non.add('m6-kits-urgence');
  }
  if (_voitAjoute(cx, 'm6-rappels-lots', 'm6-lots')) {
    src.add(_srcAjoute(cx, 'm6-rappels-lots', 'm6-lots', 'rappelsLots'));
    final lots = cx.col('lots');
    final rappels = cx.col('rappelsLots');
    final ouverts = rappels.where((x) => ralEtat(x, lots) != ralClos).toList();
    rows.add(['Rappels de lots ouverts', '${ouverts.length}']);
    for (final row in _parCode([for (final x in ouverts) ralEtat(x, lots)], ralStatuts)) {
      rows.add(['  ${row[0]}', row[1]]);
    }
    final bloquees = ouverts.fold<double>(0, (a, x) => a + ralUnitesBloquees(x, lots));
    if (bloquees > 0) lignes.add('${_q(bloquees)} unité(s) bloquée(s) par les rappels ouverts.');
  } else {
    non.add('m6-rappels-lots');
  }
  return _comptes(cx, 'I54', 'Pharmacie : dispensations, kits d’urgence et rappels de lots, ${pl.libelle}', rows, src, non, lignes);
}

// --- I55 : achats --------------------------------------------------------------------------------------------------------------------------------

ReponseAst _i55(ContexteAst cx, ReconnaissanceAst r, String q) {
  final pl = _plageMois(r, cx);
  final src = <SourceAst>[], rows = <List<String>>[], non = <String>[], lignes = <String>['La dette envers les fournisseurs se lit par la question des fournisseurs (deux chiffres et l’écart).'];
  if (cx.peutVoirEcran('m7-receptions')) {
    src.add(const SourceAst('m7-receptions', 'commandes'));
    final attente = [for (final c in cx.col('commandes')) if (const ['validee', 'transmise', 'partielle'].contains(c['statutCommande'])) c];
    rows.add(['Commandes en attente de livraison', '${attente.length}']);
    for (final s in const ['validee', 'transmise', 'partielle']) {
      final n = attente.where((c) => c['statutCommande'] == s).length;
      if (n > 0) rows.add(['  ${libelleCommande(s)}', '$n']);
    }
    if (attente.isNotEmpty) lignes.add('Commandes attendues : ${[for (final c in attente.take(8)) '${c['reference'] ?? '—'} (${c['fournisseurNom'] ?? c['fournisseur'] ?? '—'})'].join(' ; ')}.');
  } else {
    non.add('m7-receptions');
  }
  if (cx.peutVoirEcran('m7-livraisons')) {
    src.add(const SourceAst('m7-livraisons', 'livraisons'));
    final l = [for (final x in cx.col('livraisons')) if (_dans(x['date'], pl.debut, pl.fin)) x];
    rows.add(['Livraisons reçues, ${pl.libelle}', '${l.length}']);
    rows.add(['  dont avec écart', '${l.where((x) => x['statutReception'] == 'ecart').length}']);
  } else {
    non.add('m7-livraisons');
  }
  if (cx.peutVoirEcran('m7-pv-reception-consommables') || cx.peutVoirEcran('m7-pv-reception-reactifs')) {
    src.add(SourceAst(cx.peutVoirEcran('m7-pv-reception-consommables') ? 'm7-pv-reception-consommables' : 'm7-pv-reception-reactifs', 'pvReceptions'));
    final natures = {if (cx.peutVoirEcran('m7-pv-reception-consommables')) 'consommables', if (cx.peutVoirEcran('m7-pv-reception-reactifs')) 'reactifs'};
    final l = [for (final x in cx.col('pvReceptions')) if (natures.contains(x['nature']) && _dans(x['date'], pl.debut, pl.fin)) x];
    rows.add(['Procès-verbaux de réception', '${l.length}']);
    final par = <String, int>{};
    for (final x in l) {
      final c = '${x['conclusion'] ?? ''}'.trim().isEmpty ? 'Conclusion non renseignée' : '${x['conclusion']}';
      par[c] = (par[c] ?? 0) + 1;
    }
    for (final e in par.entries) {
      rows.add(['  ${e.key}', '${e.value}']);
    }
  } else {
    non.add('m7-pv-reception-consommables');
  }
  if (_voitAjoute(cx, 'm7-retours-fournisseurs', 'm7-ecarts')) {
    src.add(_srcAjoute(cx, 'm7-retours-fournisseurs', 'm7-ecarts', 'retoursFournisseurs'));
    final t = cx.col('retoursFournisseurs');
    final ouverts = t.where((x) => rtfEtat(x) != rtfClos).toList();
    rows.add(['Retours fournisseurs non clos', '${ouverts.length}']);
    for (final row in _parCode([for (final x in ouverts) rtfEtat(x)], rtfStatuts)) {
      rows.add(['  ${row[0]}', row[1]]);
    }
    final v = rtfValeurARecouvrer(t);
    if (v > 0) lignes.add('Valeur expédiée qui attend son avoir : ${money(v)}.');
  } else {
    non.add('m7-retours-fournisseurs');
  }
  return _comptes(cx, 'I55', 'Achats : commandes, livraisons, réceptions et retours, ${pl.libelle}', rows, src, non, lignes);
}

// --- I56 : activité par secteur (décision de l'utilisateur du 11/12/2026) -------------------------------------------------------------------------

ReponseAst _i56(ContexteAst cx, ReconnaissanceAst r, String q) {
  // Sous le droit de l'écran « Direction » (modèle de l'écran ajouté « Rapport d'activité par secteur », cité quand l'agent le voit) ; le calcul est celui de l'écran.
  if (!_voitAjoute(cx, 'pil-activite-secteurs', 'dash-direction')) {
    return _refusLecture('I56', 'Vous n’avez pas le droit de lire le rapport d’activité par secteur', [_nonLu(const ['dash-direction'], cx)]);
  }
  final pl = _plageMois(r, cx);
  final src = [_srcAjoute(cx, 'pil-activite-secteurs', 'dash-direction', 'factures')];
  final params = cx.col('parametres');
  final rap = actRapportSecteurs(
    secteursTexte: reglageTexteA(params, actCleSecteurs, cx.jour),
    rattachementsTexte: reglageTexteA(params, actCleRattachements, cx.jour),
    catalogue: cx.col('tarifs'),
    factures: cx.col('factures'),
    consultations: cx.col('consultations'),
    du: pl.debut,
    au: pl.fin,
  );
  if (!rap.ok) return _refusLecture('I56', rap.refus!.motif, [rap.refus!.geste]);
  final rows = <List<String>>[
    for (final s in rap.secteurs)
      [s.secteur.libelle, s.total == null ? '$actNonCalculable (${s.motif})' : (s.secteur.mode == actModeRecettes ? money(s.total!) : _q(s.total))],
  ];
  final lignes = <String>[
    'Des nombres d’actes facturés et, pour la pharmacie, un montant : aucun patient n’est nommé ; le détail par acte se lit à l’écran.',
    ...rap.remarques,
    if (rap.nonRattaches.isNotEmpty) '${rap.nonRattaches.length} acte(s) du catalogue rattaché(s) à aucun secteur : à rattacher par le réglage.',
  ];
  return _rep('I56', 'Activité par secteur, ${pl.libelle}', lignes, src, tableau: TableauAst(const ['Secteur', 'Total'], rows));
}
