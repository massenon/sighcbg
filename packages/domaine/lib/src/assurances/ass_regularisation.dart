/// LA CARTE SAISIE À LA CAISSE, À VÉRIFIER, ET LA RÉGULARISATION DES FACTURES DÉJÀ ÉMISES (décision de l'utilisateur du 10/12/2026).
///
///  * Une couverture AJOUTÉE ou MODIFIÉE depuis la caisse est marquée « à vérifier par l'Assurance » ([assMarqueAVerifier]) ; le service Assurance (ou la caisse) la CONFIRME
///    ([assConfirmationCarte] : la marque tombe) ou la CORRIGE (modales de « Assurés et cartes »).
///  * Après une correction, les factures DÉJÀ ÉMISES du patient depuis la date d'effet ([assFacturesTouchees]) se régularisent, une à une ou par sélection, APRÈS confirmation
///    explicite : un AVOIR qui annule la pièce, puis une NOUVELLE facture aux bonnes parts (moteurs d'avoir et d'émission existants). Une pièce émise ne se réécrit jamais.
///  * L'ÉCART ([assEcartRegularisation]) dit ce qu'il faut réclamer au patient ou à l'assureur, ou rendre au patient.
///  * Une pièce déjà CONSOLIDÉE dans une facture mensuelle émise à la compagnie se régularise AUSSI : le logiciel crée un AVENANT à cette facture mensuelle, qui reprend l'avoir et la
///    nouvelle facture avec l'écart à réclamer ou à rendre à l'assureur (`ass_avenant_mere.dart`, décision de l'utilisateur du 10/12/2026) ; [assFacturesTouchees] le dit sur la
///    ligne (`consolideeDans`).
///
/// Pur : vecteurs `test/vecteurs/ass_regularisation.json`.
library;

String _t(Object? v) => '${v ?? ''}'.trim();
num _n(Object? v) => v is num ? v : (num.tryParse(_t(v).replaceAll(',', '.')) ?? 0);

/// La marque « à vérifier » posée sur la couverture saisie à la caisse.
Map<String, Object?> assMarqueAVerifier({required String par, required String le, required String quoi}) => {
      'aVerifier': true,
      'aVerifierDepuis': le,
      'aVerifierPar': par,
      'aVerifierMotif': quoi == 'ajoutee' ? 'Couverture ajoutée à la caisse' : 'Couverture modifiée à la caisse',
    };

/// La confirmation de la carte : la marque tombe, qui et quand restent.
Map<String, Object?> assConfirmationCarte({required String par, required String le}) => {'aVerifier': false, 'verifieePar': par, 'verifieeLe': le};

/// La couverture porte-t-elle la marque « à vérifier » ?
bool assCarteAVerifier(Map<String, Object?>? couverture) => couverture != null && couverture['aVerifier'] == true;

/// Les factures DÉJÀ ÉMISES du patient [patientId] depuis [depuis] (AAAA-MM-JJ ; vide : toutes), à régulariser après une correction de sa carte : ni pro-forma, ni avoir, ni
/// archivée, ni déjà régularisée, ni entièrement annulée par ses avoirs ; triées par date. Chacune dit si elle est consolidée dans une facture mère ÉMISE (`consolideeDans`).
List<Map<String, Object?>> assFacturesTouchees(Iterable<Map<String, Object?>> factures, Object? patientId,
    {String depuis = '', Iterable<Map<String, Object?>> facturesMere = const []}) {
  final pid = _t(patientId);
  final r = <Map<String, Object?>>[];
  for (final f in factures) {
    if (_t(f['patientId']) != pid || pid.isEmpty) continue;
    if (f['statut'] == 'archive' || f['proforma'] == true || f['type'] == 'Avoir' || _n(f['montantTTC']) <= 0) continue;
    if (_t(f['numero']).isEmpty || _t(f['numero']).startsWith('PRO')) continue;
    if (_t(f['regulariseePar']).isNotEmpty) continue;
    if (_n(f['montantAvoirs']) >= _n(f['montantTTC'])) continue;
    final jour = _t(f['date']).length >= 10 ? _t(f['date']).substring(0, 10) : _t(f['date']);
    if (depuis.isNotEmpty && jour.compareTo(depuis) < 0) continue;
    String? mere;
    for (final m in facturesMere) {
      if (m['statut'] == 'archive' || m['etat'] == 'brouillon') continue;
      if (((m['piecesFilles'] as List?) ?? const []).contains(f['numero'])) mere = _t(m['numero']);
    }
    r.add({...f, if (mere != null) 'consolideeDans': mere});
  }
  r.sort((a, b) => _t(a['date']).compareTo(_t(b['date'])));
  return r;
}

/// Les lignes à RÉÉMETTRE d'une facture régularisée : la prestation telle qu'elle a été facturée (nature, désignation, quantité, prix, remise, catégorie, service, régime, article),
/// sans ses parts ni son règlement (le moteur d'émission les recalcule avec la carte corrigée). Un taux saisi à la caisse reste celui que le caissier a posé.
List<Map<String, Object?>> assLignesAReemettre(Map<String, Object?> facture) => [
      for (final x in (facture['lignes'] as List? ?? const []))
        if (x is Map)
          {
            for (final k in const [
              'nature', 'designation', 'quantite', 'prixUnitaire', 'prixNet', 'remiseUnitaire', 'remisePct', 'motifRemise', 'categorie', 'secteur', 'regime', 'produitId', 'code',
              'tauxSaisi', 'groupeTaxePrestation'
            ])
              if (x[k] != null) k: x[k],
          }
    ];

/// L'ÉCART d'une régularisation : l'ancienne pièce (ses parts et ce que le patient a DÉJÀ payé) contre les nouvelles parts. Rend ce qu'il faut réclamer au patient, lui rendre,
/// réclamer à l'assureur ou lui rendre (les deux derniers : la différence de la part de l'assureur).
({num ancienPatient, num ancienAssureur, num nouveauPatient, num nouveauAssureur, num dejaPaye, num aReclamerPatient, num aRendrePatient, num aReclamerAssureur, num aRendreAssureur})
    assEcartRegularisation({required Map<String, Object?> ancienne, required num nouvellePartPatient, required num nouvellePartAssureur}) {
  final ap = _n(ancienne['partPatient']), aa = _n(ancienne['partAssurance'] ?? ancienne['partAssureur']), paye = _n(ancienne['montantPaye']);
  num pos(num x) => x > 0 ? x : 0;
  return (
    ancienPatient: ap,
    ancienAssureur: aa,
    nouveauPatient: nouvellePartPatient,
    nouveauAssureur: nouvellePartAssureur,
    dejaPaye: paye,
    aReclamerPatient: pos(nouvellePartPatient - paye),
    aRendrePatient: pos(paye - nouvellePartPatient),
    aReclamerAssureur: pos(nouvellePartAssureur - aa),
    aRendreAssureur: pos(aa - nouvellePartAssureur),
  );
}

/// L'écart en clair, pour l'écran et le journal.
String assEcartTexte(({num ancienPatient, num ancienAssureur, num nouveauPatient, num nouveauAssureur, num dejaPaye, num aReclamerPatient, num aRendrePatient, num aReclamerAssureur, num aRendreAssureur}) e,
    String Function(num) money) {
  final l = [
    if (e.aReclamerPatient > 0) 'à réclamer au patient : ${money(e.aReclamerPatient)}',
    if (e.aRendrePatient > 0) 'à rendre au patient : ${money(e.aRendrePatient)}',
    if (e.aReclamerAssureur > 0) 'à réclamer à l’assureur : ${money(e.aReclamerAssureur)}',
    if (e.aRendreAssureur > 0) 'à déduire de l’assureur : ${money(e.aRendreAssureur)}',
  ];
  return l.isEmpty ? 'aucun écart' : l.join(' ; ');
}
