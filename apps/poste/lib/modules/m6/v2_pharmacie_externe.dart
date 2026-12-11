import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/facture_sortie_poste.dart' show FactureSortiePoste;
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m10/rhc_assurance_m10.dart' show apOuvrirVerification;
import '../m2/cs_commun.dart' show sessionDe, stockDe;
import 'v2_commun.dart';
import 'v4_filtres.dart' show filtrePeriodeV4;

/// PHARMACIE EXTERNE — LA VENTE AU COMPTOIR (Direction, 06/12/2026) : le patient se présente avec une ordonnance du dehors. Le dispensateur compose la vente
/// (« brouillon »), l'ENVOIE À LA CAISSE (« envoyé en caisse ») ; une fois réglée, elle se délivre dans le tableau du dessus, ligne par ligne, par le moteur de
/// délivrance existant (« payé et délivré »). Rien n'est encaissé ici.
///
/// L'ENVOI À LA CAISSE passe par le geste UNIQUE de prescription (`csPrescrire`) : il écrit l'ordonnance, la pièce de caisse avec ses parts (assureur, assuré) et la
/// tâche de dispensation bloquée. Aucune règle de facturation n'est recopiée ici. Les DROITS D'ASSURANCE affichés sont LUS à la cascade du contrat
/// (`stkDroitsPharmacie`) : ils informent, ils ne décident de rien — la part assureur d'une pièce est calculée par la caisse.
///
/// RG-02 : le total est au prix d'achat, sans marge. LE CLIENT DE PASSAGE SANS DOSSIER (Direction, 06/12/2026) se sert ici en « client libre » : la vente compose ses
/// lignes au PAMP (`stkLignesClientLibre`, refus nommés) et part au CIRCUIT CAISSE EXISTANT (« Facturation », client libre : comptant intégral, ni crédit ni chèque,
/// RL-CL-01 à 05, tenus par la caisse) ; aucune ordonnance n'est écrite, la délivrance suit le règlement.
/// Collection : `ventesComptoir` (les ventes composées, créée à l'usage).
class SectionComptoir extends StatelessWidget {
  const SectionComptoir({super.key});

  static StkDroitsAssurance _droits(ContexteEcran c, Fiche? patient, {String designation = ''}) {
    final m = c.magasin;
    return stkDroitsPharmacie(
        patient: patient,
        couvertures: m.collection('couverturesAssurance').actives,
        souscripteurs: m.collection('souscripteurs').actives,
        garanties: m.collection('garanties').actives,
        jour: iso(c.aujourdhui),
        designation: designation,
        // Tiers payant suspendu ou résilié (Direction, 08/12/2026) : la vente se règle au comptant, le motif le dit.
        assureurs: m.collection('assureurs').toutes);
  }

  /// La valeur du choix « client libre » dans la liste des patients.
  static const idClientLibre = '__libre__';

  static Fiche? _patient(Magasin m, Object? code) => m.collection('patients').actives.where((p) => '${p['code']}' == '${code ?? ''}').firstOrNull;

  static String _texteDroits(StkDroitsAssurance d) => d.couvert
      ? 'Assuré — ${d.assureur}${d.souscripteur.isEmpty ? '' : ' (${d.souscripteur})'} : ${d.taux == null ? 'taux non renseigné' : 'pharmacie prise en charge à ${pourcent(d.taux)}'}. Règle appliquée : ${d.regle}.'
      : (d.assureur.isEmpty ? d.motif : '${d.assureur} — ${d.motif}');

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection('ventesComptoir');
    return ListenableBuilder(
        listenable: Listenable.merge([col, m.collection('ordonnances'), m.collection('patients')]),
        builder: (context, _) {
          final ordonnances = m.collection('ordonnances');
          final lignes = [
            for (final v in col.actives)
              () {
                final patient = _patient(m, v['patientCode']);
                final d = _droits(c, patient);
                return <String, Object?>{
                  ...v,
                  '_statut': v['clientLibre'] == true && v['statutVente'] != 'annule' && v['envoyeLe'] != null
                      ? 'envoye_caisse'
                      : stkStatutVenteComptoir(v, v['ordonnanceId'] == null ? null : ordonnances.parId(v['ordonnanceId'])),
                  '_compagnie': d.assureur.isEmpty ? 'Particulier' : d.assureur,
                  // LE CIRCUIT du client (spécification consolidée) : particulier, assuré M9, personnel M10 ; le client libre se facture à « Facturation ».
                  '_circuit': stkCircuitClient(patient: patient, piece: v),
                  '_articles': [for (final l in (v['lignes'] as List? ?? const [])) if (l is Map) '${l['produit']} × ${nombre(l['quantite'])}'].join(', '),
                  '_total': stkTotalVente(v, m.collection('produits').actives),
                };
              }()
          ];
          return TableauSigh(
            titre: 'Ventes au comptoir',
            lignes: lignes,
            taillePage: 10,
            triInitial: 'date',
            sensInitial: 'desc',
            nomExport: 'ventes-comptoir',
            libelleRecherche: 'Patient, n° d’ordonnance, article…',
            messageVide: 'Aucune vente au comptoir.',
            indiceVide: 'Composer la vente, puis l’envoyer à la caisse : elle se délivre une fois réglée.',
            proposerImport: false,
            filtres: [
              FiltreTableau(nom: '_circuit', libelle: 'Circuit', options: [for (final x in stkCircuitsClient) OptionChamp(x.$1, x.$2)]),
              FiltreTableau(nom: '_compagnie', libelle: 'Compagnie ou particulier', options: optionsDistinctes(lignes, '_compagnie')),
              FiltreTableau(nom: '_statut', libelle: 'Statut', options: [for (final s in stkStatutsComptoir) OptionChamp(s.$1, s.$2)]),
              FiltreTableau(nom: 'dispensateur', libelle: 'Dispensateur', options: optionsDistinctes(lignes, 'dispensateur')),
              // 08/12/2026 : période de la vente.
              filtrePeriodeV4(c),
            ],
            actions: [
              // Un bon de prise en charge du personnel (M10) se vérifie à l'écran de M10, ouvert ici pour la pharmacie : une dispensation M10 sort en FEFO, valorisée
              // au PAMP, SANS facture DGI (`stkSortieDotationPersonnel`).
              BoutonSigh(libelle: 'Vérifier un bon', icone: LucideIcons.scanLine, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => apOuvrirVerification(context, c, lieu: 'pharmacie')),
              if (c.droit.editer) BoutonSigh(libelle: 'Nouvelle vente au comptoir', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _composer(context, c, null)),
            ],
            colonnes: [
              ColonneTableau(cle: 'date', libelle: 'Date', texte: (v) => dateV2(v['date'])),
              ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (v) => '${v['patient'] ?? ''}${'${v['patientCode'] ?? ''}'.isEmpty ? '' : ' — ${v['patientCode']}'}'),
              ColonneTableau(cle: '_circuit', libelle: 'Circuit', texte: (v) => stkLibelleCircuitClient(v['_circuit'])),
              const ColonneTableau(cle: '_compagnie', libelle: 'Compagnie'),
              ColonneTableau(cle: 'numeroOrdonnance', libelle: 'N° d’ordonnance', texte: (v) => '${v['ordonnanceNumero'] ?? v['numeroOrdonnance'] ?? ''}'),
              const ColonneTableau(cle: '_articles', libelle: 'Articles', triable: false),
              ColonneTableau(cle: '_total', libelle: 'Total (prix d’achat)', droite: true, valeur: (v) => v['_total'], texte: (v) => montantV2(v['_total'])),
              const ColonneTableau(cle: 'dispensateur', libelle: 'Dispensateur'),
              ColonneTableau(
                  cle: '_statut',
                  libelle: 'Statut',
                  texte: (v) => stkLibelleStatutComptoir(v['_statut']),
                  rendu: (_, v) => BadgeSigh(stkLibelleStatutComptoir(v['_statut']), ton: tonEtatV2('${v['_statut']}'))),
            ],
            actionsLigne: (ctx, v) => [
              if (v['_statut'] == 'brouillon' && c.droit.editer) ...[
                BoutonSigh(libelle: 'Envoyer à la caisse', icone: LucideIcons.send, taille: TailleBouton.sm, onPressed: () => _envoyer(context, c, col.parId(v['id']) ?? v)),
                BoutonIcone(icone: LucideIcons.pencil, libelle: 'Reprendre le brouillon', onPressed: () => _composer(context, c, col.parId(v['id']))),
              ],
              BoutonIcone(icone: LucideIcons.shieldCheck, libelle: 'Droits d’assurance', onPressed: () => _voirDroits(context, c, v)),
              if (v['_statut'] == 'envoye_caisse' || v['_statut'] == 'paye_delivre')
                BoutonIcone(icone: LucideIcons.tag, libelle: 'Étiquettes de posologie', onPressed: () => _etiquettes(context, c, v)),
              if (v['_statut'] == 'brouillon' && c.droit.annuler)
                BoutonIcone(
                    icone: LucideIcons.ban,
                    libelle: 'Annuler le brouillon',
                    onPressed: () {
                      final undo = col.mettreAJour(v['id'], {'statutVente': 'annule', 'annulePar': acteur(c).nom, 'annuleLe': c.aujourdhui.toIso8601String()});
                      ToastsSigh.afficher(context, 'Brouillon annulé.', type: TypeToast.succes, annuler: undo);
                    }),
            ],
          );
        });
  }

  /// Composer (ou reprendre) une vente. Deux issues : « Enregistrer le brouillon » et « Envoyer à la caisse ».
  static void _composer(BuildContext ecran, ContexteEcran c, Fiche? brouillon) {
    final m = c.magasin;
    final produits = m.collection('produits').actives;
    final entete = ControleurFormulaire([
      ChampDef(
          nom: 'patientCode',
          libelle: 'Patient',
          type: TypeChamp.select,
          recherche: true,
          sansPreselection: true,
          indicatif: 'Choisir le patient…',
          aide: 'Un client de passage sans dossier : « Client libre » (comptant intégral à la caisse, ni crédit ni chèque).',
          options: [const OptionChamp(idClientLibre, 'Client libre (client de passage sans dossier)'), for (final p in trierPar(m.collection('patients').actives, (p) => p['code'])) OptionChamp('${p['code']}', '${p['code']} — ${p['nom'] ?? ''} ${p['prenom'] ?? ''}')]),
      const ChampDef(nom: 'numeroOrdonnance', libelle: 'N° de l’ordonnance présentée', aide: 'Le numéro porté par l’ordonnance du prescripteur, s’il y en a un.'),
      const ChampDef(nom: 'prescripteur', libelle: 'Prescripteur', col: ColChamp.plein),
    ], {
      'patientCode': brouillon?['clientLibre'] == true ? idClientLibre : (brouillon?['patientCode'] ?? ''),
      'numeroOrdonnance': brouillon?['numeroOrdonnance'] ?? '',
      'prescripteur': brouillon?['prescripteur'] ?? '',
    });
    final editeur = EditeurLignesStock(ecran, produits, posologie: true, initiales: [for (final l in (brouillon?['lignes'] as List? ?? const [])) if (l is Map) l.cast<String, Object?>()]);

    Fiche? enregistrer() {
      final libre = entete['patientCode'] == idClientLibre;
      final patient = libre ? null : _patient(m, entete['patientCode']);
      final fiche = <String, Object?>{
        'date': brouillon?['date'] ?? c.aujourdhui.toIso8601String(),
        'patientCode': libre ? '' : '${entete['patientCode'] ?? ''}',
        'patientId': patient?['id'],
        'patient': libre ? 'Client libre' : (patient == null ? '' : '${patient['nom'] ?? ''} ${patient['prenom'] ?? ''}'.trim()),
        'clientLibre': libre,
        'numeroOrdonnance': '${entete['numeroOrdonnance'] ?? ''}'.trim(),
        'prescripteur': '${entete['prescripteur'] ?? ''}'.trim(),
        'lignes': editeur.lignes,
        'dispensateur': acteur(c).nom,
        'statut': 'actif',
      };
      if (editeur.lignes.isEmpty && fiche['patientCode'] == '' && !libre) {
        ToastsSigh.afficher(ecran, 'VENTE_VIDE : rien à enregistrer.', type: TypeToast.attention, detail: 'Choisir le patient ou ajouter une ligne.');
        return null;
      }
      final col = m.collection('ventesComptoir');
      if (brouillon == null) return col.inserer(fiche, prefixe: 'VCO').fiche;
      col.mettreAJour(brouillon['id'], fiche);
      return col.parId(brouillon['id']);
    }

    afficherModale<void>(ecran,
        titre: brouillon == null ? 'Nouvelle vente au comptoir' : 'Reprendre la vente',
        sousTitre: 'Le total est au prix d’achat. La vente se règle à la caisse, puis se délivre.',
        taille: TailleModale.xl,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormulaireSigh(controleur: entete),
          const SizedBox(height: 8),
          // Les droits d'assurance du patient choisi, LUS au contrat : ils changent avec le patient, jamais par une saisie.
          ListenableBuilder(
              listenable: entete,
              builder: (_, __) {
                final p = _patient(m, entete['patientCode']);
                return p == null ? const SizedBox.shrink() : NoteSigh(_texteDroits(_droits(c, p)), ton: TonSigh.info, icone: LucideIcons.shieldCheck);
              }),
          const SizedBox(height: 16),
          CorpsEditeurLignes(editeur: editeur, titre: 'Articles vendus', produits: produits),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Enregistrer le brouillon',
                  icone: LucideIcons.save,
                  variante: VarianteBouton.secondaire,
                  onPressed: () {
                    if (enregistrer() == null) return;
                    fermer();
                    ToastsSigh.afficher(ecran, 'Brouillon enregistré.', type: TypeToast.succes);
                  }),
              BoutonSigh(
                  libelle: 'Envoyer à la caisse',
                  icone: LucideIcons.send,
                  onPressed: () {
                    final f = enregistrer();
                    if (f == null) return;
                    if (_envoyer(ecran, c, f)) fermer();
                  }),
            ]).whenComplete(() {
      entete.dispose();
      editeur.liberer();
    });
  }

  /// L'ENVOI À LA CAISSE : contrôle (refus nommé), puis le geste unique de prescription. Vrai si la pièce est partie.
  static bool _envoyer(BuildContext ecran, ContexteEcran c, Fiche vente) {
    // DOTATIONS (Direction, 08/12/2026) : le stock issu d'un DON ne se vend jamais (« Produit issu d'un don — vente interdite ») ; il se remet gratuitement à « Dons & gratuités ».
    final don = dotRefusVenteStockDon(
        lignes: [for (final l in (vente['lignes'] as List? ?? const [])) if (l is Map) l.cast<String, Object?>()],
        produits: c.magasin.collection('produits').actives,
        lots: c.magasin.collection('lots').actives);
    if (don != null) {
      direRefus(ecran, StkRefus(don.code, don.motif, don.geste));
      return false;
    }
    if (vente['clientLibre'] == true) return _envoyerClientLibre(ecran, c, vente);
    final m = c.magasin;
    try {
      stkControlerVenteComptoir(vente, produits: m.collection('produits').actives);
    } on StkRefus catch (e) {
      direRefus(ecran, e);
      return false;
    }
    final ResultatPrescription res;
    try {
      res = csPrescrire(
          stockDe(c),
          {
            'patientCode': vente['patientCode'],
            'medecin': '${vente['prescripteur'] ?? ''}'.isEmpty ? 'Prescripteur extérieur' : vente['prescripteur'],
            'diagnostic': 'Vente au comptoir${'${vente['numeroOrdonnance'] ?? ''}'.isEmpty ? '' : ' — ordonnance n° ${vente['numeroOrdonnance']}'}',
            'date': c.aujourdhui.toUtc().toIso8601String(),
            'origine': 'comptoir',
            'medicaments': [
              for (final l in (vente['lignes'] as List? ?? const []))
                if (l is Map) {'produitId': l['produitId'], 'produit': l['produit'], 'quantite': l['quantite'], 'posologie': l['posologie'] ?? '', 'duree': l['duree'] ?? ''}
            ],
          },
          sessionDe(c));
    } on RefusCs catch (e) {
      ToastsSigh.afficher(ecran, 'ENVOI_CAISSE_REFUSE : ${e.message}', type: TypeToast.erreur, detail: 'Corriger la vente (prix d’achat de l’article, patient), puis l’envoyer de nouveau.', duree: const Duration(seconds: 12));
      return false;
    }
    // Une vente au comptoir est emportée par le patient : chaque ligne relève de la pharmacie EXTERNE, quelle que soit la forme de l'article.
    final ord = res.ordonnance;
    m.collection('ordonnances').mettreAJour(ord['id'], {
      'origine': 'comptoir',
      'venteComptoirId': vente['id'],
      'dispensateur': acteur(c).nom,
      if ('${vente['numeroOrdonnance'] ?? ''}'.isNotEmpty) 'numeroOrdonnanceExterne': vente['numeroOrdonnance'],
      'medicaments': [
        for (final l in (m.collection('ordonnances').parId(ord['id'])?['medicaments'] as List? ?? const []))
          if (l is Map) {...l.cast<String, Object?>(), 'voie': 'orale'}
      ],
    });
    m.collection('ventesComptoir').mettreAJour(vente['id'], {
      'ordonnanceId': ord['id'],
      'ordonnanceNumero': ord['numero'],
      'factureId': res.facture['id'],
      'factureNumero': res.facture['numero'],
      'envoyeLe': c.aujourdhui.toIso8601String(),
      'envoyePar': acteur(c).nom,
    });
    ToastsSigh.afficher(ecran, 'Vente envoyée à la caisse — pièce ${res.facture['numero']}.',
        type: res.aValoriser.isEmpty ? TypeToast.succes : TypeToast.attention,
        detail: [
          'Ordonnance ${ord['numero']}',
          if (res.aValoriser.isNotEmpty) 'NON VENDU (prix d’achat à fixer) : ${res.aValoriser.map((r) => r['produit']).join(', ')}',
          'elle se délivre une fois réglée',
        ].join(' · '),
        duree: const Duration(seconds: 10));
    return true;
  }

  /// LE CLIENT LIBRE part au circuit caisse existant : les lignes au PAMP sont déposées pour « Facturation » (client libre), qui encaisse au comptant intégral et émet la
  /// pièce normalisée. Rien n'est encaissé ni déstocké ici.
  static bool _envoyerClientLibre(BuildContext ecran, ContexteEcran c, Fiche vente) {
    final m = c.magasin;
    final List<Fiche> lignes;
    try {
      lignes = stkLignesClientLibre(vente, m.collection('produits').actives);
    } on StkRefus catch (e) {
      direRefus(ecran, e);
      return false;
    }
    FactureSortiePoste.enAttente.value = {
      'clientLibre': true,
      'origine': 'comptoir',
      'venteComptoirId': vente['id'],
      'lignes': lignes,
    };
    m.collection('ventesComptoir').mettreAJour(vente['id'], {'envoyeLe': c.aujourdhui.toIso8601String(), 'envoyePar': acteur(c).nom});
    ToastsSigh.afficher(ecran, 'Vente du client libre envoyée à la caisse.',
        type: TypeToast.succes, detail: 'À encaisser à « Facturation » (client libre) : comptant intégral, ni crédit, ni chèque, ni virement.', duree: const Duration(seconds: 10));
    c.aller('m8-facturation');
    return true;
  }

  static void _voirDroits(BuildContext ecran, ContexteEcran c, Fiche v) {
    final patient = _patient(c.magasin, v['patientCode']);
    final lg = [for (final l in (v['lignes'] as List? ?? const [])) if (l is Map) l.cast<String, Object?>()];
    final d = _droits(c, patient);
    afficherModale<void>(ecran,
        titre: 'Droits d’assurance à la pharmacie',
        sousTitre: 'Lecture seule : la part de l’assureur est calculée par la caisse.',
        taille: TailleModale.md,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Patient', patient == null ? 'Non choisi' : '${patient['nom'] ?? ''} ${patient['prenom'] ?? ''} — ${patient['code']}'),
            ('Compagnie', d.assureur.isEmpty ? 'Particulier' : d.assureur),
            ('Souscripteur', d.souscripteur.isEmpty ? '—' : d.souscripteur),
            ('Taux pharmacie', d.couvert ? (d.taux == null ? 'non renseigné' : pourcent(d.taux)) : 'non couvert'),
            ('Règle appliquée', d.motif),
          ]),
          if (patient != null && d.assureur.isNotEmpty && lg.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final l in lg)
              () {
                final dl = _droits(c, patient, designation: '${l['produit']}');
                return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('${l['produit']} : ${dl.couvert ? '${dl.taux == null ? 'taux non renseigné' : pourcent(dl.taux)} — ${dl.regle}' : 'non couvert'}', style: const TextStyle(fontSize: 14, height: 20 / 14)));
              }(),
          ],
        ]),
        pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
  }

  /// LES ÉTIQUETTES DE POSOLOGIE de la vente : une étiquette par ligne, à coller sur la boîte (un bloc par étiquette sur la feuille, comme les étiquettes de rayon).
  static void _etiquettes(BuildContext ecran, ContexteEcran c, Fiche v) {
    final m = c.magasin;
    final ord = m.collection('ordonnances').parId(v['ordonnanceId']);
    final lg = [for (final l in ((ord?['medicaments'] ?? v['lignes']) as List? ?? const [])) if (l is Map) l.cast<String, Object?>()];
    afficherApercu(
        ecran,
        PieceA4(
          titre: 'Étiquettes de posologie',
          sousTitre: 'Ordonnance ${ord?['numero'] ?? v['numeroOrdonnance'] ?? ''}',
          reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          lieuDate: false,
          blocs: [
            for (final l in lg) ...[
              BlocTexte(
                  stkEtiquettePosologie(
                          ligne: l,
                          produit: m.collection('produits').parId(l['produitId']),
                          patient: '${v['patient'] ?? ''}',
                          date: '${l['delivreLe'] ?? iso(c.aujourdhui)}',
                          dispensateur: '${v['dispensateur'] ?? ''}',
                          ordonnance: '${ord?['numero'] ?? ''}')
                      .join('\n'),
                  solidaire: true),
              const BlocTexte('— — — — — — — — — — — — — — — — — — — —'),
            ]
          ],
        ));
  }
}
