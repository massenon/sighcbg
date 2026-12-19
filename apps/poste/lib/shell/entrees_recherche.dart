import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/magasin.dart';
import '../donnees/tarifs_poste.dart';
import '../kit/champ_sensible.dart' show AccesSensible;

String _t(Object? x) => x == null ? '' : '$x';

String _sans(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

String _joindre(Iterable<String> morceaux) => morceaux.where((x) => x.trim().isNotEmpty).join(' · ');

String _prix(Object? v) => v == null ? 'tarif à valider' : money(v, avecDevise: false);

/// L'INDEX DE LA RECHERCHE : une entrée par chose qu'on peut retrouver, pour les NEUF types de fiches (Direction, 23/11/2026). L'identifiant porté est celui de la fiche (elle s'ouvre PAR
/// identifiant). Les champs cherchés sont l'identification (nom, code, numéro, référence, sigle) : jamais une donnée que le rôle n'a pas le droit de lire (RG-13). Un résultat de laboratoire
/// n'est indexé que pour un rôle qui lit les résultats d'analyses (`resultats_analyses`) : son existence, le patient et l'examen sont déjà des informations de santé.
List<EntreeRecherche> entreesDeRecherche(Magasin m, {required AccesSensible acces, required DateTime aujourdhui}) {
  final out = <EntreeRecherche>[];

  for (final p in m.collection('patients').actives) {
    out.add(EntreeRecherche(
        type: TypeFiche.patient,
        id: _t(p['id']),
        libelle: _sans('${_t(p['nom'])} ${_t(p['prenom'])}'),
        sousTitre: _joindre([_t(p['code']), if (acces.peut('coordonnees')) _t(p['quartier'])]),
        champs: [_t(p['code']), _sans('${_t(p['prenom'])} ${_t(p['nom'])}')],
        ecran: 'm1-patient-profil',
        icone: 'user'));
  }

  for (final f in m.collection('factures').actives) {
    if (f['numero'] == null || f['proforma'] == true) continue;
    out.add(EntreeRecherche(
        type: TypeFiche.facture,
        id: _t(f['id']),
        libelle: _t(f['numero']),
        sousTitre: _joindre([_t(f['patient']), money(f['montantTTC'], avecDevise: false), _reglement(f)]),
        champs: [_t(f['patient']), _t(f['patientCode']), _t(f['numeroMecef'])],
        ecran: 'm8-facture-fiche',
        icone: 'receipt-text'));
  }
  for (final f in m.collection('facturesFournisseurs').actives) {
    out.add(EntreeRecherche(
        type: TypeFiche.facture,
        id: _t(f['id']),
        libelle: _t(f['reference']),
        sousTitre: _joindre([_t(f['fournisseurNom'] ?? f['fournisseur']), money(f['montantFacture'], avecDevise: false), f['statutPaiement'] == 'payee' ? 'payée' : 'à payer']),
        champs: [_t(f['numeroFournisseur']), _t(f['fournisseurNom']), _t(f['fournisseur']), _t(f['blRef']), _t(f['commandeRef'])],
        ecran: 'm7-facture-fournisseur-fiche',
        icone: 'receipt-text'));
  }

  for (final f in m.collection('fournisseurs').actives) {
    out.add(EntreeRecherche(
        type: TypeFiche.fournisseur,
        id: _t(f['id']),
        libelle: _t(f['nom']),
        sousTitre: _joindre([_t(f['code']), _t(f['type']), _t(f['ville'])]),
        champs: [_t(f['code']), _t(f['type']), _t(f['ville'])],
        ecran: 'm7-fournisseur-fiche',
        icone: 'truck'));
  }

  for (final a in m.collection('assureurs').actives) {
    final conv = _t(a['convention']);
    out.add(EntreeRecherche(
        type: TypeFiche.compagnie,
        id: _t(a['id']),
        libelle: _t(a['nom']),
        sousTitre: _joindre([_t(a['code']), 'Convention ${conv.isEmpty ? 'non renseignée' : conv}']),
        champs: [_t(a['code']), _t(a['sigle'])],
        ecran: 'm9-compagnie-fiche',
        icone: 'shield'));
  }

  for (final e in m.collection('personnel').actives) {
    out.add(EntreeRecherche(
        type: TypeFiche.agent,
        id: _t(e['id']),
        libelle: _t(e['nomComplet']),
        sousTitre: _joindre(['Mat. ${_t(e['matricule'])}', _t(e['poste']), _t(e['service'])]),
        champs: [_t(e['matricule']), _t(e['poste']), _t(e['service']), _t(e['fonction'])],
        ecran: 'm10-employe-profil',
        icone: 'id-card'));
  }

  for (final p in m.collection('produits').actives) {
    out.add(EntreeRecherche(
        type: TypeFiche.produit,
        id: _t(p['id']),
        libelle: _t(p['designation']),
        sousTitre: _joindre([_t(p['code']), 'stock ${_t(p['stock'])} ${_t(p['unite'])}'.trim()]),
        champs: [_t(p['code']), _t(p['categorie'])],
        ecran: 'm6-produit-fiche',
        icone: 'pill'));
  }

  for (final a in TarifsPoste.actes(m, aujourdhui: aujourdhui)) {
    out.add(EntreeRecherche(
        type: TypeFiche.acte,
        id: _t(a['id']),
        libelle: _t(a['libelle']),
        sousTitre: _joindre([_t(a['secteur']), a['nonCouvert'] == true ? '${_prix(a['prix'])} · non couvert' : _prix(a['prix'])]),
        champs: [_t(a['code']), _t(a['secteur']), _t(a['famille'])],
        ecran: 'cfg-acte-fiche',
        icone: 'stethoscope'));
  }

  for (final p in m.collection('pieces').actives) {
    out.add(EntreeRecherche(
        type: TypeFiche.piece,
        id: _t(p['id']),
        libelle: _t(p['reference']),
        sousTitre: _joindre([_t(p['libelle']), _t(p['patient']), _t(p['dateDelivrance'])]),
        champs: [_t(p['libelle']), _t(p['sigle']), _t(p['patient']), _t(p['patientCode']), _t(p['medecin'])],
        ecran: 'm1-piece-fiche',
        icone: 'file-badge'));
  }

  for (final x in m.collection('soignants').actives) {
    out.add(EntreeRecherche(
        type: TypeFiche.prescripteur,
        id: _t(x['id']),
        libelle: _t(x['nomComplet']),
        sousTitre: _joindre([_t(x['poste']), _t(x['qualite'])]),
        champs: [_t(x['poste']), _t(x['qualite'])],
        ecran: 'm14-soignant-fiche',
        icone: 'user-round-cog'));
  }

  for (final a in TarifsPoste.analyses(m, aujourdhui: aujourdhui)) {
    out.add(EntreeRecherche(
        type: TypeFiche.analyse,
        id: _t(a['id']),
        libelle: _t(a['designation']),
        sousTitre: _joindre([_t(a['categorie']), _prix(a['prix']), _t(a['echantillon'])]),
        champs: [_t(a['code']), _t(a['categorie']), _t(a['echantillon'])],
        ecran: 'cfg-analyse-fiche',
        icone: 'flask-conical'));
  }

  for (final k in m.collection('comptes').actives) {
    final num = _t(k['num'] ?? k['numero']);
    out.add(EntreeRecherche(
        type: TypeFiche.compte,
        id: _t(k['id']),
        libelle: '$num : ${_t(k['libelle'] ?? k['intitule'])}',
        sousTitre: _joindre(['Classe ${_t(k['classe'])}', _t(k['journal'])]),
        champs: [num, _t(k['libelle'] ?? k['intitule'])],
        ecran: 'm12-compte-fiche',
        icone: 'book-open'));
  }

  if (acces.peut('resultats_analyses')) {
    for (final d in m.collection('demandesAnalyses').actives) {
      final saisi = '${d['resultat'] ?? ''}'.trim().isNotEmpty || (d['valeurs'] is List && (d['valeurs'] as List).isNotEmpty);
      if (!saisi) continue;
      out.add(EntreeRecherche(
          type: TypeFiche.resultat,
          id: _t(d['id']),
          libelle: _t(d['reference']),
          sousTitre: _joindre([_t(d['analyse']), _t(d['patient']), _t(d['dateHeure']).split('T').first, _t(d['etatAnalyse'])]),
          champs: [_t(d['analyse']), _t(d['codeAnalyse']), _t(d['patient']), _t(d['patientCode']), _t(d['categorie'])],
          ecran: 'm5-resultat-fiche',
          icone: 'flask-conical'));
    }
  }
  return out;
}

/// Le règlement d'une facture, en un mot pour le sous-titre.
String _reglement(Map<String, Object?> f) => switch ('${f['statutPaiement']}') {
      'soldee' => 'soldée',
      'partielle' => 'partielle',
      'impayee' => 'impayée',
      final s => s == 'null' ? '' : s,
    };
