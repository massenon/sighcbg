import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../impression/identite_poste.dart';
import '../../donnees/magasin.dart';
import '../../donnees/session_caisse_poste.dart';
import '../../donnees/tarifs_poste.dart';
import '../../impression/apercu.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../donnees/normalisation_mecef.dart';
import 'annonce_normalisation.dart';
import 'commun.dart';
import 'session_ecrans.dart';
import 'impression.dart';

const _naturesLigne = [
  OptionChamp('acte', 'Acte / consultation'),
  OptionChamp('analyse', 'Analyse de laboratoire'),
  OptionChamp('medicament', 'Médicament'),
  OptionChamp(natureLigneConsommable, 'Consommable'),
  OptionChamp('hospitalisation', 'Journée d’hospitalisation'),
  OptionChamp('libre', 'Ligne libre'),
];

const _libellesNature = {
  'acte': 'Acte',
  'analyse': 'Analyse',
  'medicament': 'Médicament',
  natureLigneConsommable: 'Consommable',
  'hospitalisation': 'Hospitalisation',
  'libre': 'Divers',
};

/// Un article proposé au catalogue : libellé, prix, et ce qui décide de sa catégorie de garantie (secteur) ou de son stock (produit).
typedef _Article = ({
  String libelle,
  num prix,
  String? produitId,
  String? secteur
});

/// `m8-facturation` — « Nouvelle facture » : patient, prestations, prise en charge (RG-09) par ligne, encaissement.
/// Un patient non assuré reçoit UNE pièce ; un assuré dont les lignes se partagent en reçoit DEUX (`-A` couvert, `-B` non couvert) —
/// la décision vit dans `packages/domaine` (`emettreFacture`), rejouée sur les vecteurs de l'écran réel de la maquette.
class EcranFacturation extends StatefulWidget with EcranMaquette {
  const EcranFacturation({super.key});

  @override
  String get titre => 'Nouvelle facture';

  @override
  String get description =>
      'Établissement d’une facture : sélection du patient, ajout des prestations et médicaments, calcul de la prise en charge et encaissement.';

  @override
  String get regle =>
      'Les médicaments sont ajoutés au prix d’achat, sans marge. La prise en charge assurance n’est appliquée que si la carte est valide à la date de facturation.';

  @override
  State<EcranFacturation> createState() => _EtatFacturation();
}

class _EtatFacturation extends State<EcranFacturation> {
  final List<Fiche> _lignes = [];
  ContexteEcran? _c;

  late ControleurFormulaire _patient;
  late ControleurFormulaire _client;
  static const _idLibre = '__libre__';
  late ControleurFormulaire _nature;
  late ControleurFormulaire _ajout;
  late ControleurFormulaire _reglement;
  List<Fiche> _patients = const [];
  List<_Article> _articles = const [];
  String _natureVue = '';
  int? _articleVu;

  // Les contrôleurs dépendent du magasin (patients, natures) : ils naissent au premier `build`, quand le contexte existe.
  bool _pret = false;
  void _preparer(ContexteEcran c) {
    _pret = true;
    final m = c.magasin;
    _patients = trierPar(m.collection('patients').actives, (p) => p['code']);
    final natures = trierPar(
        m.collection('naturesFacture').actives, (x) => x['ordre']);
    _patient = ControleurFormulaire([
      ChampDef(
          nom: 'patient',
          libelle: 'Patient',
          type: TypeChamp.select,
          col: ColChamp.plein,
          recherche: true,
          indicatif: 'Choisir un patient',
          options: [
            const OptionChamp(_idLibre, 'Client libre (vente sans dossier patient)'),
            for (final p in _patients)
              OptionChamp('${p['id']}', '${p['nom']} ${p['prenom']}')
          ])
    ], {
      'patient': _patients.isEmpty ? '' : '${_patients.first['id']}'
    });
    _client = ControleurFormulaire(const [
      ChampDef(
          nom: 'clientNom',
          libelle: 'Nom du client (facultatif)',
          col: ColChamp.demi,
          aide: 'Laissé vide, la pièce porte « Client libre ». Aucun dossier patient n’est ouvert, aucun code CBG consommé.'),
      ChampDef(nom: 'clientTelephone', libelle: 'Téléphone (facultatif)', col: ColChamp.demi),
    ], const {});
    _client.addListener(() => setState(() {}));
    _nature = ControleurFormulaire([
      ChampDef(
          nom: 'nature',
          libelle: 'Nature de la facture',
          type: TypeChamp.select,
          col: ColChamp.plein,
          requis: true,
          indicatif: '— Nature de la facture —',
          options: [
            for (final x in natures)
              OptionChamp('${x['libelle']}', '${x['libelle']}')
          ])
    ]);
    _ajout = ControleurFormulaire([
      const ChampDef(
          nom: 'nature',
          libelle: 'Nature',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.tiers,
          options: _naturesLigne),
      const ChampDef(
          nom: 'prestation',
          libelle: 'Prestation',
          type: TypeChamp.select,
          col: ColChamp.demi,
          indicatif: 'Choisir une prestation',
          recherche: true,
          condition: (
            controle: 'nature',
            quand: ['acte', 'analyse', 'medicament', natureLigneConsommable, 'hospitalisation']
          )),
      const ChampDef(
          nom: 'designation',
          libelle: 'Désignation',
          col: ColChamp.demi,
          indicatif: 'Désignation de la prestation',
          condition: (controle: 'nature', quand: ['libre'])),
      const ChampDef(
          nom: 'quantite', libelle: 'Qté', type: TypeChamp.nombre, col: ColChamp.tiers),
      const ChampDef(
          nom: 'prix',
          libelle: 'Prix unitaire',
          type: TypeChamp.nombre,
          col: ColChamp.tiers),
      const ChampDef(
          nom: 'remise',
          libelle: 'Remise',
          type: TypeChamp.nombre,
          col: ColChamp.tiers),
      const ChampDef(
          nom: 'typeRemise',
          libelle: 'Type de remise',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.tiers,
          options: [OptionChamp('pct', '%'), OptionChamp('montant', 'FCFA')]),
      const ChampDef(
          nom: 'motif',
          libelle: 'Motif de remise',
          type: TypeChamp.select,
          col: ColChamp.tiers,
          indicatif: 'Sans remise',
          options: [
            OptionChamp('personnel', 'Remise personnel'),
            OptionChamp('client', 'Remise client'),
            OptionChamp('direction', 'Geste commercial'),
          ]),
    ], {
      'nature': 'acte',
      'quantite': '1',
      'prix': '0',
      'remise': '0',
      'typeRemise': 'pct',
    });
    _reglement = ControleurFormulaire([
      ChampDef(
          nom: 'mode',
          libelle: 'Mode de règlement',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          options: [
            // Les types de versement EN SERVICE (paramètres de la caisse), jamais une liste écrite ici.
            for (final t in typesVersementEnService(m.collection(colTypesVersement).toutes)) OptionChamp(t.code, t.libelle)
          ]),
      const ChampDef(
          nom: 'regle',
          libelle: 'Montant réglé (FCFA)',
          type: TypeChamp.nombre,
          col: ColChamp.plein),
      const ChampDef(
          nom: 'dissocier',
          libelle:
              'Opération de caisse détachée du dossier patient (vente au comptoir)',
          type: TypeChamp.case_,
          col: ColChamp.plein),
    ], {
      'regle': '0'
    });
    _patient.addListener(_majPatient);
    _ajout.addListener(_majAjout);
    _remplirArticles(m);
  }

  @override
  void dispose() {
    if (_pret) {
      _patient.dispose();
      _client.dispose();
      _nature.dispose();
      _ajout.dispose();
      _reglement.dispose();
    }
    super.dispose();
  }

  bool get _clientLibre => '${_patient['patient']}' == _idLibre;

  /// Le client libre n'est PAS un patient : une fiche de passage, sans identifiant, sans code, sans couverture. Il ne s'écrit nulle part au répertoire.
  Fiche? get _patientCourant {
    if (_clientLibre) {
      final nom = '${_client['clientNom'] ?? ''}'.trim();
      return {'id': null, 'code': null, 'nom': nom.isEmpty ? 'Client libre' : nom, 'prenom': ''};
    }
    return _patients.where((p) => '${p['id']}' == '${_patient['patient']}').firstOrNull;
  }

  void _majPatient() => setState(() => _proposerReglement());

  // --- catalogue ---------------------------------------------------------------------------------------------------
  void _remplirArticles(Magasin m) {
    final nature = '${_ajout['nature']}';
    final jour = _c?.aujourdhui ?? DateTime.now();
    final liste = <_Article>[];
    switch (nature) {
      case 'acte':
        // La liste des actes est celle du RÉFÉRENTIEL de prix, au prix EN VIGUEUR le jour de la pièce (PRD-TARIFS, lot T6) : jamais une liste de lecture.
        for (final a in TarifsPoste.actes(m, aujourdhui: jour)) {
          // Un acte SANS prix en vigueur reste LISTÉ, dit « prix à définir » et ne s'ajoute pas (refus nommé à l'ajout) : le taire ferait croire qu'il n'existe pas, le mettre à 0 le donnerait.
          liste.add((
            libelle: a['prix'] == null ? '${a['libelle']} — prix à définir' : '${a['libelle']}',
            prix: a['prix'] == null ? 0 : n(a['prix']),
            produitId: null,
            secteur: a['secteur'] as String?
          ));
        }
        if (liste.isEmpty) {
          liste.add((
            libelle: 'Aucun acte au référentiel — prix à définir (Tarifs et prix)',
            prix: 0,
            produitId: null,
            secteur: null
          ));
        }
      case 'analyse':
        for (final a in TarifsPoste.analyses(m, aujourdhui: jour)) {
          liste.add((
            libelle: a['prix'] == null ? '${a['designation']} — prix à définir' : '${a['designation']}',
            prix: a['prix'] == null ? 0 : n(a['prix']),
            produitId: null,
            secteur: null
          ));
        }
      case 'medicament':
      case natureLigneConsommable:
        // Le stock nomme ses consommables (catégorie de produit) : la nature « Consommable » les propose, « Médicament » ne les propose plus (le brouillard de caisse les ventile à part).
        for (final p in m.collection('produits').actives) {
          if (n(p['stockDetail']) <= 0) continue;
          if (produitEstConsommable(p) != (nature == natureLigneConsommable)) continue;
          liste.add((
            libelle:
                '${p['designation']} (${nombre(p['stockDetail'])} ${p['unite']})',
            prix: n(p['prixVente']),
            produitId: '${p['id']}',
            secteur: null
          ));
        }
      case 'hospitalisation':
        for (final t in TarifsPoste.typesChambre(m, aujourdhui: jour)) {
          liste.add((
            libelle: 'Journée — chambre ${t['label']}',
            prix: n(t['tarif']),
            produitId: null,
            secteur: null
          ));
        }
    }
    _articles = liste;
    _natureVue = nature;
    _articleVu = null;
    final champ = _ajout.champs.firstWhere((c) => c.nom == 'prestation');
    _ajout.champs[_ajout.champs.indexOf(champ)] = ChampDef(
        nom: champ.nom,
        libelle: champ.libelle,
        type: TypeChamp.select,
        col: champ.col,
        indicatif: champ.indicatif,
        recherche: true,
        condition: champ.condition,
        options: [
          for (final (i, x) in liste.indexed)
            OptionChamp('$i', x.libelle)
        ]);
    if (liste.isNotEmpty && nature != 'libre') {
      _articleVu = 0;
      _ajout.poser('prestation', '0');
      _ajout.poser('prix', '${liste.first.prix}');
    } else {
      _ajout.poser('prestation', '');
    }
  }

  void _majAjout() {
    final m = _c!.magasin;
    if ('${_ajout['nature']}' != _natureVue) {
      _remplirArticles(m);
      return;
    }
    final i = int.tryParse('${_ajout['prestation']}');
    if (i != null && i != _articleVu && i < _articles.length) {
      _articleVu = i;
      _ajout.poser('prix', '${_articles[i].prix}');
    }
  }

  // --- calcul ------------------------------------------------------------------------------------------------------
  List<Fiche> _liste(String collection) =>
      _c!.magasin.collection(collection).actives;

  TotauxEmission _totaux() => totauxEmission(
        patient: _patientCourant,
        lignes: _lignes,
        date: iso(_c!.aujourdhui),
        couvertures: _liste('couverturesAssurance'),
        souscripteurs: _liste('souscripteurs'),
        garanties: _liste('garanties'),
      );

  void _proposerReglement() {
    if (_c == null) return;
    // Un montant entier se saisit sans décimale : « 5000 », jamais « 5000.0 » (la part patient est un double).
    final part = _totaux().partPatient;
    _reglement.poser('regle', part == part.roundToDouble() ? '${part.round()}' : '$part');
  }

  // --- gestes ------------------------------------------------------------------------------------------------------
  void _ajouter() {
    final v = _ajout;
    final nature = '${v['nature']}';
    _Article? art;
    String designation;
    if (nature == 'libre') {
      designation = '${v['designation'] ?? ''}'.trim();
      if (designation.isEmpty) {
        ToastsSigh.afficher(context, 'Saisir une désignation.',
            type: TypeToast.erreur);
        return;
      }
    } else {
      final i = int.tryParse('${v['prestation']}');
      art = i == null || i >= _articles.length ? null : _articles[i];
      if (art == null) {
        ToastsSigh.afficher(context, 'Sélectionner une prestation.',
            type: TypeToast.erreur);
        return;
      }
      designation = art.libelle;
    }
    // « Plus aucun montant nul » (16/11/2026) : une prestation sans prix en vigueur se dit « prix à définir » et ne s'ajoute pas ; le prix se propose à « Tarifs et prix ».
    final refusPrix = refusPrixADefinir(designation, v['prix']);
    if (refusPrix != null) {
      ToastsSigh.afficher(context, refusPrix.motif, type: TypeToast.erreur, detail: refusPrix.geste);
      return;
    }
    final produit = art?.produitId == null
        ? null
        : _c!.magasin.collection('produits').parId(art!.produitId);
    final deja = _lignes
        .where((l) => art?.produitId != null && l['produitId'] == art!.produitId)
        .fold<num>(0, (a, l) => a + n(l['quantite']));
    try {
      _lignes.add(ligneSaisie(
        nature: nature,
        designation: designation,
        quantite: nombreOuZero(v['quantite']),
        prixUnitaire: nombreOuZero(v['prix']),
        produitId: art?.produitId,
        secteur: art?.secteur,
        remise: nombreOuZero(v['remise']),
        typeRemise: '${v['typeRemise']}',
        motifRemise: '${v['motif'] ?? ''}',
        stockDetail: produit == null ? null : n(produit['stockDetail']),
        dejaSurLaFacture: deja,
      ));
    } on RefusEmission catch (r) {
      ToastsSigh.afficher(context, r.motif, type: TypeToast.erreur);
      return;
    }
    _ajout.poser('quantite', '1');
    _ajout.poser('remise', '0');
    if (nature == 'libre') _ajout.poser('designation', '');
    setState(_proposerReglement);
  }

  ResultatEmission _emettre(bool proforma) {
    final c = _c!;
    return emettreFacture(
      patient: _patientCourant!,
      lignes: _lignes,
      dateRepartition: iso(c.aujourdhui),
      dateFacture: iso(c.aujourdhui),
      type: '${_nature['nature']}',
      mode: '${_reglement['mode']}',
      // E6 (corrigé le 31/10/2026) : le rang est celui de la SÉRIE de l'année (millésime de la date de la pièce), archivées comprises.
      rangDebut: rangSerieFactures(
              prefixeSerieFacture(proforma: proforma, dateFacture: iso(c.aujourdhui)),
              c.magasin.collection('factures').toutes) -
          1,
      reglement: nombreOuZero(_reglement['regle']),
      proforma: proforma,
      dissocier: _clientLibre || _reglement['dissocier'] == true,
      // L'état du module MECEF, lu dans les fermetures en vigueur et PASSÉ au moteur (P0-5) : fermé, la pièce ne porte aucun champ fiscal.
      mecefActif: mecefEnService(c.magasin),
      couvertures: _liste('couverturesAssurance'),
      souscripteurs: _liste('souscripteurs'),
      garanties: _liste('garanties'),
      produits: [
        for (final p in _liste('produits'))
          {'id': p['id'], 'stockDetail': p['stockDetail'], 'stock': p['stock']}
      ],
    );
  }

  /// Le nom du responsable qui a autorisé la remise exceptionnelle de la pièce en cours (vide : aucune autorisation donnée).
  String _remiseAutorisePar = '';

  /// Le refus nommé de la remise au-delà du seuil ; s'il existe des responsables autorisés, la modale permet de poser leur autorisation (nommée, tracée sur la pièce), puis l'émission reprend.
  void _demanderAutorisationRemise(RefusSession refus) {
    final m = _c!.magasin;
    final autorisateurs = SessionCaissePoste.autorisateursRemise(m);
    ToastsSigh.afficher(context, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 12));
    if (autorisateurs.isEmpty) return;
    final form = ControleurFormulaire([
      ChampDef(
          nom: 'autorisePar',
          libelle: 'Remise autorisée par',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          options: [for (final a in autorisateurs) OptionChamp(a.nom, a.nom)]),
    ], {'autorisePar': autorisateurs.first.nom});
    afficherModale<void>(context,
        titre: 'Remise exceptionnelle : autorisation',
        sousTitre: 'Seul un responsable qui détient le geste « Autoriser une remise exceptionnelle » peut l’autoriser',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('remise:autoriser'),
                  libelle: 'Autoriser et émettre',
                  icone: LucideIcons.badgeCheck,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    _remiseAutorisePar = '${v['autorisePar']}';
                    fermer();
                    _enregistrer(false);
                  }),
            ]);
  }

  void _enregistrer(bool proforma) {
    if (_lignes.isEmpty || _patientCourant == null) {
      ToastsSigh.afficher(context, 'Ajouter au moins une prestation.',
          type: TypeToast.erreur);
      return;
    }
    final c = _c!;
    final m = c.magasin;
    if (_clientLibre && '${_nature['nature']}' == 'hospitalisation') {
      ToastsSigh.afficher(context, 'Une hospitalisation exige un dossier patient.',
          type: TypeToast.erreur, detail: 'Le client libre n’a pas de dossier : choisir un patient du répertoire.');
      return;
    }
    // LA REMISE EXCEPTIONNELLE (Direction, 23/11/2026, nuit) : au-delà du seuil réglé aux paramètres de caisse (proposition de 10 % de la pièce, à valider), l'émission exige l'autorisation d'un
    // rôle qui détient le geste `caisse_autoriser_remise` : refus nommé sans.
    if (!proforma) {
      final t = _totaux();
      final refus = SessionCaissePoste.controlerRemise(m, role: c.role, brut: t.brut, remises: t.remises, date: c.aujourdhui, autorisePar: _remiseAutorisePar);
      if (refus != null) {
        _remiseAutorisePar = '';
        _demanderAutorisationRemise(refus);
        return;
      }
    }
    final remiseAutorisePar = _remiseAutorisePar;
    _remiseAutorisePar = '';
    // La facture d'un PATIENT ne porte ni acheteur ni AIB (Direction de Baguidi, 16/11/2026, E3770) : plus de fenêtre « Facture normalisée » à contrôler.
    final r = _emettre(proforma);
    final annulations = <VoidCallback>[];
    final creees = <Fiche>[];
    final normalisations = <ResultatNormalisation>[];
    final factures = m.collection('factures');
    for (final p in r.pieces) {
      // Le numéro fiscal vient de la NORMALISATION, jamais d'un tirage à l'émission : une vente non soldée n'en porte pas (E2299).
      final aNormaliser = p['mecef'] == true;
      final fiche = {...p}..remove('mecef');
      if (!proforma && _totaux().remises > 0) fiche['remiseAutorisePar'] = remiseAutorisePar.isEmpty ? m.utilisateur : remiseAutorisePar;
      if (_clientLibre) {
        fiche['clientLibre'] = true;
        fiche['venteComptoir'] = true;
        fiche['clientNom'] = '${_client['clientNom'] ?? ''}'.trim();
        fiche['clientTelephone'] = '${_client['clientTelephone'] ?? ''}'.trim();
      }
      fiche['statut'] = 'actif';
      final ins = factures.inserer(fiche, prefixe: 'FAC');
      creees.add(ins.fiche);
      annulations.add(ins.annuler);
      // TOUTE VENTE SOLDÉE EST NORMALISÉE ; le refus de la normalisation ne défait pas l'émission (l'argent est reçu) : la pièce devient refusée.
      if (aNormaliser) {
        final norm = normaliserVente(m, '${ins.fiche['id']}', maintenant: c.aujourdhui);
        annulations.add(norm.annuler);
        normalisations.add(norm);
        creees[creees.length - 1] = factures.parId(ins.fiche['id'])!;
      }
      // LE COMPTABLE EST INFORMÉ DÈS L'ÉMISSION (E2260) : l'écriture du moteur d'encaissement (571 du réglé, 411 de la part assureur, 706 du total),
      // équilibrée (RG-10), en brouillon. Une pro-forma n'est pas une pièce comptable. Annuler l'émission archive ses écritures (RG-14).
      if (!proforma) {
        final ecrs = m.collection('ecritures');
        // Le règlement saisi à l'émission est UN versement du type choisi (journal), avec son écriture sur le compte de ce type ; un mode que nul type en service ne désigne retombe sur l'ancienne écriture.
        final vers = versementALEmission(ins.fiche,
            type: '${_reglement['mode']}',
            aujourdhui: iso(c.aujourdhui),
            maintenant: c.aujourdhui.toIso8601String(),
            utilisateur: m.utilisateur,
            typesFiches: m.collection(colTypesVersement).toutes,
            versementsExistants: m.collection(colVersements).toutes,
            ecritures: ecrs.actives);
        if (vers != null) {
          final colV = m.collection(colVersements);
          final v = colV.inserer(SessionCaissePoste.rattacher(m, vers.versement), prefixe: 'VRS');
          annulations.add(() => colV.sansGardes(v.annuler));
        }
        final lignesEcr = vers?.ecritures ??
            ecritureEncaissement(ins.fiche, n(ins.fiche['montantPaye']).toDouble(), iso(c.aujourdhui), ecrs.actives);
        for (final e in lignesEcr) {
          final pose = ecrs.inserer(e, prefixe: 'ECR');
          annulations.add(pose.annuler);
        }
      }
    }
    // Sortie automatique du stock pour les médicaments facturés (CDCT §10.7) : RG-03, justificatif = numéro de la pièce.
    final produits = m.collection('produits');
    final mouvements = m.collection('mouvements');
    for (final s in r.sorties) {
      annulations.add(produits.mettreAJour(s.produitId, {
        'stockDetail': s.apres.stockDetail,
        'stock': s.apres.stock,
      }));
      final prod = produits.parId(s.produitId);
      final ins = mouvements.inserer({
        'reference': 'M${(mouvements.toutes.length + 1).toString().padLeft(6, '0')}',
        'date': iso(c.aujourdhui),
        'produitId': s.produitId,
        'produit': prod?['designation'],
        'type': 'sortie',
        'typeLabel': 'Sortie',
        'quantite': s.quantite,
        'stockType': 'detail',
        'justificatif': s.justificatif,
        'utilisateur': acteur(c).nom,
        'statut': 'actif',
      }, prefixe: 'MVT');
      annulations.add(ins.annuler);
    }
    final encaisse =
        creees.fold<num>(0, (a, f) => a + n(f['montantPaye']));
    for (final nm in normalisations) {
      annoncerNormalisation(context, nm);
    }
    ToastsSigh.afficher(
        context,
        proforma
            ? 'Facture pro-forma établie.'
            : 'Facture enregistrée — ${money(encaisse)} encaissé.',
        type: TypeToast.succes,
        detail: creees.length > 1
            ? 'Deux pièces : ${creees[0]['numero']} (couvert) et ${creees[1]['numero']} (non couvert).'
            : (n(creees[0]['reliquat']) > 0
                ? 'Reliquat de ${money(creees[0]['reliquat'])} à régler.'
                : null),
        duree: const Duration(seconds: 7),
        annuler: () {
          for (final u in annulations.reversed) {
            u();
          }
          setState(() {});
        });
    imprimerFacture(context, creees[0],
        proforma: proforma, jumelle: creees.length > 1 ? creees[1] : null);
    setState(() {
      _lignes.clear();
      _proposerReglement();
    });
  }

  void _apercuTicket() {
    if (_lignes.isEmpty || _patientCourant == null) {
      ToastsSigh.afficher(context, 'Ajouter au moins une prestation.',
          type: TypeToast.erreur);
      return;
    }
    final c = _c!;
    final t = _totaux();
    final p = _patientCourant!;
    // Le ticket est un APERÇU de la pièce à venir : il porte le rang de la prochaine facture normalisée (le PLUS GRAND rang de la série de l'année + 1, archives
    // comprises), jamais le nombre de toutes les factures (point 4 du 17/11/2026).
    final rangSuivant = rangMaximal('caisse.factures', date: c.aujourdhui, existants: _c!.magasin.collection('factures').toutes) + 1;
    final assure = t.partAssureur > 0;
    // MECeF fermé (bascule P0-5) : le ticket ne porte ni bloc de certification ni base normalisée.
    final mecefActif = mecefEnService(c.magasin);
    final detail = t.repartition.lignes;
    final nonAssuree = detail.fold<num>(
        0,
        (a, l) =>
            a + (n(l['partAssureur']) > 0 ? 0 : n(l['montant'])));
    afficherApercuTicket(
        context,
        EntreeTicket(
          operateur: acteur(c).nom,
          numero: numeroFormate('caisse.tickets', date: c.aujourdhui, rang: rangSuivant),
          typeVente: assure ? 'ASSURANCE' : 'COMPTANT',
          assureur: assure ? '${p['assureurNom']}' : null,
          assure: assure ? '${p['nom']} ${p['prenom']}' : null,
          dossier: (_clientLibre || _reglement['dissocier'] == true) ? null : '${p['code']}',
          date: c.aujourdhui,
          mecef: mecefActif
              ? BlocMecef(
                  nim: 'NIM${identiteImprimeeDe(c.magasin, c.aujourdhui).ifu.substring(identiteImprimeeDe(c.magasin, c.aujourdhui).ifu.length - 8)}',
                  code: 'CODE-DGI-EN-ATTENTE',
                  compteurs: '$rangSuivant/${rangSuivant - 1} FN')
              : null,
          lignes: [
            for (final l in _lignes)
              LigneArticle(
                  designation: '${l['designation']}'.toUpperCase(),
                  quantite: n(l['quantite']),
                  prixUnitaire: n(l['prixNet'] ?? l['prixUnitaire']),
                  montant: n(l['quantite']) * n(l['prixNet'] ?? l['prixUnitaire']))
          ],
          total: t.total,
          remise: t.remises,
          partAssureur: t.partAssureur,
          partPatient: t.partPatient,
          partNonAssuree: nonAssuree,
          regle: nombreOuZero(_reglement['regle']),
          baseMecef: mecefActif ? t.partPatient : null,
        ),
        numeroFormate('caisse.tickets', date: c.aujourdhui, rang: rangSuivant));
  }

  Future<void> _nouvelleNature() async {
    final c = _c!;
    final f = ControleurFormulaire([
      const ChampDef(
          nom: 'libelle',
          libelle: 'Nature de la facture',
          requis: true,
          col: ColChamp.plein),
      ChampDef(
          nom: 'secteur',
          libelle: 'Secteur émetteur',
          type: TypeChamp.select,
          requis: true,
          options: [
            for (final s in ListesReference.valeurs('listes.cfg.secteursActivite'))
              OptionChamp(s)
          ]),
    ]);
    await afficherModale<void>(context,
        titre: 'Nouvelle nature de facture',
        taille: TailleModale.md,
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(
                  libelle: 'Annuler',
                  variante: VarianteBouton.secondaire,
                  onPressed: fermer),
              BoutonSigh(
                  libelle: 'Créer',
                  icone: LucideIcons.plus,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) return;
                    final col = c.magasin.collection('naturesFacture');
                    final libelle = '${v['libelle']}';
                    final ins = col.inserer({
                      ...v,
                      'code': libelle
                          .substring(0, libelle.length < 4 ? libelle.length : 4)
                          .toUpperCase(),
                      'ordre': col.toutes.length + 1,
                      'source': 'Créée depuis l’émission de facture',
                      'statut': 'actif',
                    }, prefixe: 'NAT');
                    fermer();
                    setState(() {
                      final natures = trierPar(col.actives, (x) => x['ordre']);
                      _nature.champs
                        ..clear()
                        ..add(ChampDef(
                            nom: 'nature',
                            libelle: 'Nature de la facture',
                            type: TypeChamp.select,
                            requis: true,
                            col: ColChamp.plein,
                            options: [
                              for (final x in natures)
                                OptionChamp('${x['libelle']}', '${x['libelle']}')
                            ]));
                      _nature.poser('nature', '${ins.fiche['libelle']}');
                    });
                    ToastsSigh.afficher(context,
                        'Nature « ${ins.fiche['libelle']} » créée et sélectionnée.',
                        type: TypeToast.succes,
                        detail: 'Elle est désormais proposée à toute la caisse.');
                  }),
            ]);
  }

  // --- rendu -------------------------------------------------------------------------------------------------------
  /// La caisse par sessions (23/11/2026) : sans session OUVERTE, aucune commande (voir `GardeSessionCaisse`).
  @override
  Widget build(BuildContext context) => GardeSessionCaisse(enfant: _corps);

  Widget _corps(BuildContext context) {
    final c = ContexteEcran.of(context);
    _c = c;
    if (!_pret) _preparer(c);
    return LayoutBuilder(builder: (context, k) {
      final principal = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _cartePatient(c),
            const SizedBox(height: 16),
            _cartePrestations(c),
          ]);
      final lateral = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _carteRecap(),
            const SizedBox(height: 16),
            _carteActions(c),
            const SizedBox(height: 16),
            _carteRappels(),
          ]);
      if (k.maxWidth < 1024) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          principal,
          const SizedBox(height: 16),
          lateral,
        ]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 2, child: principal),
        const SizedBox(width: 16),
        Expanded(child: lateral),
      ]);
    });
  }

  Widget _cartePatient(ContexteEcran c) => CarteSigh(
        titre: 'Patient et nature de la facture',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LayoutBuilder(builder: (_, k) {
            final patient = FormulaireSigh(controleur: _patient);
            final nature = Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: FormulaireSigh(controleur: _nature)),
                  const SizedBox(width: 8),
                  if (c.droit.editer)
                    BoutonSigh(
                        libelle: 'Nouvelle nature',
                        icone: LucideIcons.plus,
                        taille: TailleBouton.sm,
                        variante: VarianteBouton.secondaire,
                        onPressed: _nouvelleNature),
                ]);
            return k.maxWidth < 640
                ? Column(children: [patient, const SizedBox(height: 12), nature])
                : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(child: patient),
                    const SizedBox(width: 12),
                    Expanded(child: nature),
                  ]);
          }),
          if (_clientLibre) ...[
            const SizedBox(height: 12),
            FormulaireSigh(controleur: _client),
          ],
          const SizedBox(height: 12),
          _infoAssurance(c),
        ]),
      );

  Widget _infoAssurance(ContexteEcran c) {
    final p = _patientCourant;
    if (p == null) return const SizedBox.shrink();
    if (_clientLibre) {
      return const NoteSigh(
          'Client libre : vente au comptoir sans dossier patient, intégralement à la charge du client. Aucune prise en charge, aucun code CBG consommé.',
          icone: LucideIcons.userRound);
    }
    if (!(p['assureur'] != null && p['assureur'] != '')) {
      return const NoteSigh(
          'Patient non assuré : la facturation est intégrale à sa charge.');
    }
    final valide = carteValide(p, _liste('couverturesAssurance'),
        iso(c.aujourdhui));
    final expiration = DateTime.tryParse('${p['carteExpiration'] ?? ''}');
    if (valide) {
      return NoteSigh(
          'Couverture ${p['assureurNom']} — prise en charge ${p['tauxPriseEnCharge']} %. Carte valide jusqu’au ${expiration == null ? '—' : dateFR(expiration)}.',
          ton: TonSigh.succes,
          icone: LucideIcons.shieldCheck);
    }
    return NoteSigh(
        'Carte expirée le ${expiration == null ? '—' : dateFR(expiration)}. La prise en charge ne peut pas être appliquée : la facturation est intégrale au patient.',
        ton: TonSigh.danger,
        icone: LucideIcons.shieldAlert);
  }

  Widget _cartePrestations(ContexteEcran c) => CarteSigh(
        titre: 'Prestations facturées',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormulaireSigh(controleur: _ajout),
          const SizedBox(height: 12),
          // Sans le droit d'écrire, l'écran de facturation se lit : ajouter une prestation à une pièce qu'on ne pourra pas émettre serait une promesse (RG-13).
          if (c.droit.editer) ...[
            Align(
                alignment: Alignment.centerLeft,
                child: BoutonSigh(
                    libelle: 'Ajouter',
                    icone: LucideIcons.plus,
                    onPressed: _ajouter)),
            const SizedBox(height: 12),
          ],
          _tableauLignes(),
        ]),
      );

  Widget _tableauLignes() {
    if (_lignes.isEmpty) {
      return const VideSigh('Aucune prestation ajoutée.',
          icone: LucideIcons.receipt);
    }
    final t = _totaux();
    TextStyle style([Color? couleur, bool gras = false]) => TextStyle(
        color: couleur ?? JetonsShell.slate700,
        fontSize: 13,
        fontWeight: gras ? FontWeight.w600 : FontWeight.w400);
    Widget cellule(String texte,
            {bool droite = false, Color? couleur, bool gras = false}) =>
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(texte,
                textAlign: droite ? TextAlign.right : TextAlign.left,
                style: style(couleur, gras)));
    Widget entete(String texte, {bool droite = false}) => Container(
        color: JetonsShell.slate50,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Text(texte,
            textAlign: droite ? TextAlign.right : TextAlign.left,
            style: const TextStyle(
                color: JetonsShell.slate500,
                fontSize: 12,
                fontWeight: FontWeight.w600)));
    return Container(
      decoration: BoxDecoration(
          border: Border.all(color: JetonsShell.slate200),
          borderRadius: BorderRadius.circular(8)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 760),
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              border: const TableBorder(
                  horizontalInside: BorderSide(color: JetonsShell.slate200)),
              children: [
                TableRow(children: [
                  entete('Désignation'),
                  entete('Qté', droite: true),
                  entete('P.U.', droite: true),
                  entete('Remise', droite: true),
                  entete('P.U net', droite: true),
                  entete('Montant', droite: true),
                  entete('Part ass.', droite: true),
                  entete('Part pat.', droite: true),
                  entete(''),
                ]),
                for (final (i, l) in _lignes.indexed)
                  () {
                    final d = i < t.repartition.lignes.length
                        ? t.repartition.lignes[i]
                        : const <String, Object?>{};
                    final net = n(l['prixNet'] ?? l['prixUnitaire']);
                    final remise = n(l['remiseUnitaire']);
                    return TableRow(children: [
                      Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${l['designation']}',
                                    style: const TextStyle(
                                        color: JetonsShell.slate800,
                                        fontSize: 14)),
                                Text(
                                    '${_libellesNature['${l['nature']}'] ?? l['nature']}${l['motifRemise'] != null ? ' · remise ${l['motifRemise']}' : ''}${d['motif'] != null ? ' · ${d['motif']}' : ''}',
                                    style: const TextStyle(
                                        color: JetonsShell.slate400,
                                        fontSize: 12)),
                              ])),
                      cellule(nombre(l['quantite']), droite: true),
                      cellule(m(l['prixUnitaire']), droite: true),
                      cellule(
                          remise > 0
                              ? '- ${m(remise)}${l['remisePct'] != null && n(l['remisePct']) > 0 ? ' (${nombre(l['remisePct'])} %)' : ''}'
                              : '—',
                          droite: true,
                          couleur: remise > 0
                              ? JetonsShell.warning700
                              : JetonsShell.slate300),
                      cellule(m(net), droite: true),
                      cellule(m(n(l['quantite']) * net),
                          droite: true, gras: true),
                      cellule(
                          n(d['partAssureur']) > 0 ? m(d['partAssureur']) : '—',
                          droite: true,
                          couleur: n(d['partAssureur']) > 0
                              ? JetonsShell.info600
                              : JetonsShell.slate300),
                      cellule(
                          m(d['partPatient'] != null
                              ? d['partPatient']
                              : n(l['quantite']) * net),
                          droite: true,
                          gras: true),
                      Padding(
                          padding: const EdgeInsets.all(4),
                          child: BoutonIcone(
                              icone: LucideIcons.x,
                              libelle: 'Retirer',
                              onPressed: () => setState(() {
                                    _lignes.removeAt(i);
                                    _proposerReglement();
                                  }))),
                    ]);
                  }(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _carteRecap() {
    final t = _lignes.isEmpty && _patientCourant == null ? null : _totaux();
    final brut = t?.brut ?? 0, remises = t?.remises ?? 0;
    final lignes = <(String, String)>[
      ('Total brut des prestations', money(brut)),
      if (remises > 0) ('Remises accordées', '− ${money(remises)}'),
      ('Total facturé', money(t?.total ?? 0)),
      if ((t?.partAssureur ?? 0) > 0)
        ('Part assureur', '− ${money(t!.partAssureur)}'),
      ('Part à la charge du patient', money(t?.partPatient ?? 0)),
    ];
    final partPatient = t?.partPatient ?? 0;
    final ass = t?.partAssureur ?? 0;
    return CarteSigh(
      titre: 'Récapitulatif',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, x) in lignes.indexed)
          Container(
            margin: EdgeInsets.only(top: i == lignes.length - 1 ? 4 : 0),
            padding: EdgeInsets.only(
                top: i == lignes.length - 1 ? 10 : 6, bottom: 6),
            decoration: i == lignes.length - 1
                ? const BoxDecoration(
                    border: Border(top: BorderSide(color: JetonsShell.slate200)))
                : null,
            child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(x.$1,
                      style: TextStyle(
                          color: i == lignes.length - 1
                              ? JetonsShell.slate800
                              : JetonsShell.slate500,
                          fontSize: i == lignes.length - 1 ? 14 : 12,
                          fontWeight: i == lignes.length - 1
                              ? FontWeight.w600
                              : FontWeight.w400)),
                  Text(x.$2,
                      style: TextStyle(
                          color: i == lignes.length - 1
                              ? JetonsShell.navy900
                              : JetonsShell.slate700,
                          fontSize: i == lignes.length - 1 ? 16 : 14,
                          fontWeight: i == lignes.length - 1
                              ? FontWeight.w700
                              : FontWeight.w400)),
                ]),
          ),
        const SizedBox(height: 12),
        // Point fiscal du dossier : la MECeF ne porte que la part réglée par le patient. Ni la part assureur ni les remises n'y entrent.
        NoteSigh(
            'Base MECeF : ${money(partPatient)} — seule la part réglée par le patient est normalisée.${ass > 0 ? ' La part assureur (${money(ass)}) ' : ''}${ass > 0 && remises > 0 ? 'et les remises (${money(remises)}) en sont exclues.' : (remises > 0 ? ' Les remises (${money(remises)}) en sont exclues.' : (ass > 0 ? 'en est exclue.' : ''))}',
            icone: LucideIcons.landmark),
        const SizedBox(height: 12),
        FormulaireSigh(controleur: _reglement),
        // TOUTE VENTE EST NORMALISÉE (E2299), et la facture d'un PATIENT l'est SANS acheteur ni AIB (Direction de Baguidi, 16/11/2026, E3770) : le bloc
        // « FACTURE NORMALISÉE » (IFU de l'acheteur, Nom de l'acheteur, Taux d'AIB) a disparu ; le patient paie le total. MECeF fermé (bascule P0-5) : rien à dire.
        if (_c != null && mecefEnService(_c!.magasin)) ...[
          const SizedBox(height: 12),
          const KeyedSubtree(
              key: Key('mecef:facture-patient'),
              child: NoteSigh(mecefMentionFacturePatient, icone: LucideIcons.receipt)),
        ],
      ]),
    );
  }

  Widget _carteActions(ContexteEcran c) => CarteSigh(
        titre: 'Actions',
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          // Émettre une facture est une ÉCRITURE : le profil qui ne fait que lire la caisse voit l'écran sans se voir offrir de l'alimenter.
          if (c.droit.editer) ...[
            BoutonSigh(
                libelle: 'Enregistrer et encaisser',
                icone: LucideIcons.check,
                onPressed: () => _enregistrer(false)),
            BoutonSigh(
                libelle: 'Facture pro-forma',
                icone: LucideIcons.fileText,
                variante: VarianteBouton.secondaire,
                onPressed: () => _enregistrer(true)),
          ],
          BoutonSigh(
              libelle: 'Ticket de caisse',
              icone: LucideIcons.receipt,
              variante: VarianteBouton.secondaire,
              onPressed: _apercuTicket),
        ]),
      );

  Widget _carteRappels() => const CarteSigh(
        titre: 'Rappels',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          NoteSigh('Médicaments au prix d’achat, sans marge.'),
          SizedBox(height: 8),
          NoteSigh('Prise en charge uniquement si la carte est valide.',
              ton: TonSigh.attention, icone: LucideIcons.shieldAlert),
          SizedBox(height: 8),
          NoteSigh(
              'La sortie de stock des médicaments facturés est automatique (module M6).',
              icone: LucideIcons.package),
        ]),
      );
}
