import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_installation.dart';
import '../../core/service_parametres.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import '../../shell/gestes_ecran.dart';
import '../../sync/configuration_sync.dart' show ApplicateurConfiguration;
import '../../donnees/facture_tiers_poste.dart' show transmettreFactureTiers;
import '../../donnees/session_caisse_poste.dart' show SessionCaissePoste;
import '../../donnees/config_emecef_poste.dart';
import '../../donnees/emecef_poste.dart';
import '../../donnees/mecef_poste.dart';
import '../../donnees/boitier_usb_poste.dart';
import '../../donnees/imprimantes_poste.dart';
import '../../donnees/normalisation_mecef.dart';
import '../m8/commun.dart' show ecrireAvoirEmis, idAvoirSuivant, modeDeFacture;
import '../m8/factures.dart' show axesFiltreFactures, filtreFacturesDe, libelleAxeFacture;
import '../m8/impression.dart' show imprimerTicketFacture, telechargerTicketFacture;
import '../../donnees/journal_fiscal_poste.dart';
import '../../donnees/lecture_factures_poste.dart' show lecteurFactures;
import '../pil/pil_filtres_stats.dart' show pilChampChoix;
import 'commun.dart';
import 'config_onglets.dart';
import 'gestes_fiscaux.dart';
import 'lecture_fiscale.dart';
import 'referentiel_emcf_ecran.dart';

// =====================================================================================================================
// mecef-dashboard
// =====================================================================================================================

/// `mecef-dashboard` — « Tableau de bord fiscal — MECeF » : supervision de l'émission et de la transmission des factures normalisées. Le chiffre d'affaires est le montant
/// IMPUTÉ des pièces (la part prise en charge du personnel n'y entre pas) ; l'état de la connexion est celui du DERNIER TEST RÉEL, jamais une date supposée.
class EcranMecefTableauDeBord extends StatefulWidget with EcranMaquette {
  const EcranMecefTableauDeBord({super.key});

  @override
  String get titre => 'Tableau de bord fiscal — MECeF';

  @override
  String get description =>
      'Supervision de l’émission et de la transmission des factures normalisées à l’administration fiscale.';

  @override
  State<EcranMecefTableauDeBord> createState() => _EtatTableauDeBordFiscal();
}

class _EtatTableauDeBordFiscal extends State<EcranMecefTableauDeBord> {
  /// L'instant de la dernière relecture demandée par « Actualiser » (`null` : l'écran n'a pas été relu depuis son ouverture).
  DateTime? _actualiseLe;

  /// L'ÉTAT DE LA CAISSE (décision AX, 23/11/2026) : les ventes encaissées pas encore normalisées, les avoirs en attente À PART ; un montant inconnu rend « Non calculable », jamais zéro.
  Widget _carteEtatCaisse(ContexteEcran c) {
    final e = etatCaisseMecef([
      for (final f in c.magasin.collection('factures').actives) PieceCaisseMecef.depuisJson(f),
    ], [
      for (final a in c.magasin.collection('avoirs').actives) AvoirCaisseMecef.depuisJson(a),
    ]);
    String montant(num? v, int nb) => nb == 0 ? money(0) : (v == null ? 'Non calculable' : money(v));
    return CarteSigh(
        key: const Key('mecef:etat-caisse'),
        titre: 'État de la caisse',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Ventes encaissées non normalisées', '${e.ventes}'),
            ('Montant encaissé non normalisé', montant(e.ventesMontant, e.ventes)),
            ('Avoirs pro-forma (à part)', '${e.avoirs}'),
            ('Montant des avoirs en attente', montant(e.avoirsMontant, e.avoirs)),
          ]),
          if ((e.ventes > 0 && e.ventesMontant == null) || (e.avoirs > 0 && e.avoirsMontant == null)) ...[
            const SizedBox(height: 12),
            const NoteSigh('Non calculable : au moins une pièce n’a pas de montant connu. Le total n’est pas zéro, il n’est pas affirmé.', ton: TonSigh.attention, icone: LucideIcons.circleHelp),
          ],
        ]));
  }

  /// L'ÉTAT DE LA CONNEXION : le dernier test RÉEL du compte e-MECeF et le dernier essai du boîtier, tels qu'ils ont été retenus. Jamais testé : l'écran le dit.
  Widget _carteConnexion(ContexteEcran c) {
    final mag = c.magasin;
    final mode = modeMecefDuPoste(mag, c.aujourdhui);
    final api = dernierTestEmecef(), boitier = dernierTestBoitier(mag);
    Widget voyant(DernierTestFiscal t) => BadgeSigh(t.libelleIssue, ton: t.jamais ? TonSigh.neutre : (t.ok == true ? TonSigh.succes : TonSigh.danger));
    String detail(DernierTestFiscal t) => t.jamais ? 'Jamais testé' : '${t.libelleDate}${t.detail.isEmpty ? '' : ' — ${t.detail}'}';
    return CarteSigh(
        key: const Key('mecef:connexion'),
        titre: 'État de la connexion',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Mode de certification', mecefLibellesModes[mode] ?? mode),
            ('API e-MECeF', voyant(api)),
            ('Dernier test de l’API', detail(api)),
            ('Boîtier', voyant(boitier)),
            ('Dernier essai du boîtier', detail(boitier)),
            ('NIM de ce poste', dernierNimConnu(mag) ?? 'non rendu par le dispositif'),
            if (_actualiseLe != null) ('Écran relu le', dateHeure(_actualiseLe!)),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            BoutonSigh(
                key: const Key('mecef:actualiser'),
                libelle: 'Actualiser',
                icone: LucideIcons.refreshCw,
                variante: VarianteBouton.secondaire,
                onPressed: () {
                  setState(() => _actualiseLe = c.aujourdhui);
                  ToastsSigh.afficher(context, 'Tableau de bord relu.', type: TypeToast.info);
                }),
            lienVers('Tester la connexion', () => c.aller('mecef-config')),
          ]),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('factures');
    final auj = c.aujourdhui;
    // Filtres avancés et export (Direction, 06/12/2026) : la période, le statut fiscal, la nature, le NIM et le patient bornent le registre fiscal ; l'état de la caisse et le chiffre
    // d'affaires du jour et du mois ne suivent pas la période (ils ont la leur). Filtre vide = le registre entier.
    return FiltresTableauBord(
      nom: 'tableau-bord-fiscal',
      titre: 'Tableau de bord fiscal — MECeF',
      ecoute: Listenable.merge([col, c.magasin.collection('avoirs'), c.magasin.collection('audit')]),
      axes: (c) {
        final registre = normalisees(c.magasin);
        return [
          tbChoix('statutMecef', 'Statut fiscal', 'Tous les statuts', tbDistincts(registre, 'statutMecef'), etiquette: (v) => statutsMecef[v]?.$1 ?? tbLibelleCode(v)),
          tbChoix('type', 'Nature de la facture', 'Toutes les natures', tbDistincts(registre, 'type')),
          tbChoix('statutPaiement', 'Statut du règlement', 'Tous les statuts', tbDistincts(registre, 'statutPaiement'), etiquette: (v) => statutsMetier[v]?.$1 ?? tbLibelleCode(v)),
          tbChoix('nim', 'NIM', 'Tous les NIM', nimsConnus(c.magasin)),
          tbTexte('patient', 'Patient (nom ou dossier)'),
        ];
      },
      construire: (context, fl, x) {
        final gt = groupesTaxeDuPoste(c.magasin, auj);
        bool axes(Fiche f) =>
            fl.egal('statutMecef', f['statutMecef']) &&
            fl.egal('type', f['type']) &&
            fl.egal('statutPaiement', f['statutPaiement']) &&
            fl.egal('nim', nimDe(f)) &&
            fl.contient('patient', [f['patient'], f['patientCode']]);
        final horsPeriode = [
          for (final f in normalisees(c.magasin))
            if (axes(f)) f
        ];
        final nn = [
          for (final f in horsPeriode)
            if (fl.dansPeriode(f['date'])) f
        ];
        final avoirs = [
          for (final a in c.magasin.collection('avoirs').actives)
            if (fl.dansPeriode(a['date']) && fl.egal('nim', nimDe(a)) && fl.contient('patient', [a['patient'], a['patientCode']])) a
        ];
        int nb(String s) => nn.where((f) => f['statutMecef'] == s).length;
        final validees = nn.where((f) => f['statutMecef'] == 'valide').toList();
        final enErreur = nb('rejete') + nb('a_verifier') + nb('expiree');
        final jour = iso(auj), mois = jour.substring(0, 7);
        num caDu(String prefixe) => horsPeriode.where((f) => f['statutMecef'] == 'valide' && '${f['date']}'.startsWith(prefixe)).fold<num>(0, (a, f) => a + caDe(f));
        // La TVA n'est jamais recalculée : c'est celle que la DGI a rendue pour les pièces qui la gardent, sinon « non transmis ».
        final rendues = [
          for (final f in validees)
            if (totauxDgiDe(f) != null) totauxDgiDe(f)!
        ];
        final bases = <String, num>{};
        final lignesParGroupe = <String, int>{};
        for (final f in validees) {
          basesParGroupe(f, gt.global, gt.parCategorie).forEach((g, b) {
            bases[g] = (bases[g] ?? 0) + b;
            lignesParGroupe[g] = (lignesParGroupe[g] ?? 0) + 1;
          });
        }
        final groupes = bases.keys.toList()..sort();
        final parNature = <String, int>{};
        for (final f in nn) {
          parNature['${f['type']}'] = (parNature['${f['type']}'] ?? 0) + 1;
        }
        final serie = parMois(nn, 'date', ref: auj);
        final declare = parMois(avecMontantImpute(validees), 'date', champValeur: champMontantImpute, ref: auj);

        Widget deux(Widget a, Widget b) => LayoutBuilder(builder: (_, k) {
              final l = k.maxWidth >= 1024 ? (k.maxWidth - 16) / 2 : k.maxWidth;
              return Wrap(spacing: 16, runSpacing: 16, children: [
                SizedBox(width: l, child: a),
                SizedBox(width: l, child: b)
              ]);
            });
        x.serie('Évolution des factures normalisées (12 mois)', serie.etiquettes, 'Factures émises', serie.valeurs);
        x.serie('Statut des transmissions', const ['Validées', 'En attente', 'En erreur'], 'Factures', [nb('valide'), nb('en_attente'), enErreur]);
        x.serie('Chiffre d’affaires normalisé (12 mois)', declare.etiquettes, 'Montant normalisé', declare.valeurs);
        x.serie('Ventilation par groupe de taxe', [for (final g in groupes) libelleGroupe(g)], 'Base', [for (final g in groupes) bases[g] ?? 0]);
        x.serie('Répartition par nature de facture', parNature.keys.toList(), 'Factures', parNature.values.toList());

        // Le rapport fiscal MENSUEL : une ligne par mois du registre retenu (filtres compris), exportable.
        void rapportMensuel() {
          final ventes = nn, lignes = rapportFiscalMensuel(ventes, avoirs, gt.global, gt.parCategorie, groupes);
          ColonneTableau montant(String cle, String libelle) => ColonneTableau(cle: cle, libelle: libelle, droite: true, texte: (r) => m(r[cle]), valeurExport: (r) => r[cle]);
          exporterLignes(context, nom: 'rapport-fiscal-mensuel', titre: 'Rapport fiscal mensuel', lignes: lignes, colonnes: [
            const ColonneTableau(cle: 'mois', libelle: 'Mois'),
            const ColonneTableau(cle: 'fv', libelle: 'Factures de vente (FV) normalisées', droite: true),
            montant('ca', 'Chiffre d’affaires normalisé'),
            for (final g in groupes) montant('base:$g', 'Base ${libelleGroupe(g)}'),
            montant('partAssureur', 'Part assureur'),
            montant('partAssure', 'Part assuré'),
            const ColonneTableau(cle: 'fa', libelle: 'Avoirs (FA)', droite: true),
            montant('avoirs', 'Montant des avoirs'),
            const ColonneTableau(cle: 'attente', libelle: 'En attente', droite: true),
            const ColonneTableau(cle: 'erreur', libelle: 'En erreur', droite: true),
          ]);
        }

        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (nb('rejete') > 0 || nb('en_attente') > 0) ...[
                LayoutBuilder(builder: (_, k) {
                  final l = k.maxWidth >= 640 ? (k.maxWidth - 8) / 2 : k.maxWidth;
                  return Wrap(spacing: 8, runSpacing: 8, children: [
                    if (nb('rejete') > 0)
                      SizedBox(
                          width: l,
                          child: NoteSigh(
                              '${nb('rejete')} facture(s) rejetée(s) par le dispositif fiscal — correction et réémission requises.',
                              ton: TonSigh.danger,
                              icone: LucideIcons.fileX)),
                    if (nb('en_attente') > 0)
                      SizedBox(
                          width: l,
                          child: NoteSigh(
                              '${nb('en_attente')} facture(s) en attente de transmission.',
                              ton: TonSigh.attention,
                              icone: LucideIcons.clock)),
                  ]);
                }),
                const SizedBox(height: 16),
              ],
              KpiGrilleSigh(kpis: x.kpis([
                KpiSigh(
                    libelle: 'Chiffre d’affaires normalisé du jour',
                    valeur: money(caDu(jour)),
                    icone: LucideIcons.calendarCheck,
                    ton: TonSigh.info,
                    indice: dateFR(auj)),
                KpiSigh(
                    libelle: 'Chiffre d’affaires normalisé du mois',
                    valeur: money(caDu(mois)),
                    icone: LucideIcons.calendarRange,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: 'En attente de transmission',
                    valeur: nombre(nb('en_attente')),
                    icone: LucideIcons.clock,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'En erreur',
                    valeur: nombre(enErreur),
                    icone: LucideIcons.fileX,
                    ton: TonSigh.danger,
                    indice: 'Refusées, à vérifier, expirées'),
              ])),
              // Quatre cartes au plus (Direction, 07/12/2026) : les autres indicateurs se lisent dans la ligne de synthèse et sortent à l'export comme avant (rien n'est retiré du calcul).
              SyntheseSigh(elements: () {
                final l = <(String, String)>[
                  ('Factures de vente (FV)', nombre(nn.length)),
                  ('Factures validées', nombre(validees.length)),
                  ('Avoirs (FA)', nombre(avoirs.length)),
                  ('Montant total déclaré', money(validees.fold<num>(0, (a, f) => a + caDe(f)))),
                  ('TVA rendue par la DGI', rendues.isEmpty ? libelleNonTransmis : money(rendues.fold<num>(0, (a, t) => a + t.tva))),
                  ('Taux de validation', pourcent(nn.isEmpty ? 0 : validees.length / nn.length * 100)),
                ];
                for (final e in l) {
                  x.ligne('Indicateur', e.$1, e.$2);
                }
                return l;
              }()),
              const SizedBox(height: 16),
              deux(_carteConnexion(c), _carteEtatCaisse(c)),
              const SizedBox(height: 16),
              deux(
                CarteSigh(
                    key: const Key('mecef:ventilation-groupes'),
                    titre: 'Ventilation par groupe de taxe',
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (groupes.isEmpty)
                        const Text('Aucune facture validée sur le filtre.', style: TextStyle(color: JetonsShell.slate700, fontSize: 14))
                      else
                        DescListeSigh([
                          for (final g in groupes) ('Groupe ${libelleGroupe(g)}', '${money(bases[g])} — ${nombre(lignesParGroupe[g] ?? 0)} pièce(s)'),
                        ]),
                      if (groupes.contains('')) ...[
                        const SizedBox(height: 8),
                        const NoteSigh('« Non renseigné » : ni la ligne, ni sa catégorie, ni le groupe global ne portent de groupe de taxe (Configuration fiscale › Groupes de taxe).',
                            ton: TonSigh.attention, icone: LucideIcons.triangleAlert),
                      ],
                      const SizedBox(height: 12),
                      if (peutExporterTableau(c))
                        Align(
                            alignment: Alignment.centerLeft,
                            child: BoutonSigh(
                                key: const Key('mecef:rapport-mensuel'),
                                libelle: 'Rapport fiscal mensuel',
                                icone: LucideIcons.download,
                                variante: VarianteBouton.secondaire,
                                onPressed: rapportMensuel)),
                    ])),
                CarteSigh(
                    titre: 'Statut des transmissions',
                    child: GraphiqueAnneau(
                        etiquettes: const ['Validées', 'En attente', 'En erreur'],
                        valeurs: [nb('valide'), nb('en_attente'), enErreur],
                        couleurs: const [
                          JetonsShell.success500,
                          JetonsShell.warning500,
                          JetonsShell.danger500
                        ])),
              ),
              const SizedBox(height: 16),
              deux(
                CarteSigh(
                    titre: 'Évolution des factures normalisées (12 mois)',
                    child: GraphiqueLigne(etiquettes: serie.etiquettes, series: [
                      SerieGraphique('Factures émises', serie.valeurs,
                          couleur: JetonsShell.navy900),
                    ])),
                CarteSigh(
                    titre: 'Chiffre d’affaires normalisé (12 mois)',
                    child: GraphiqueBarres(etiquettes: declare.etiquettes, series: [
                      SerieGraphique('Montant normalisé', declare.valeurs,
                          couleur: JetonsShell.navy900),
                    ])),
              ),
              const SizedBox(height: 16),
              CarteSigh(
                  titre: 'Répartition par nature de facture',
                  child: GraphiqueAnneau(
                      etiquettes: parNature.keys.toList(),
                      valeurs: parNature.values.toList())),
              const SizedBox(height: 16),
              SectionSigh(
                titre: 'Accès rapides',
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: RaccourcisSigh(aller: c.aller, items: const [
                    RaccourciDef(
                        id: 'mecef-factures',
                        icone: LucideIcons.fileBadge,
                        libelle: 'Factures normalisées',
                        detail: 'Registre fiscal'),
                    RaccourciDef(
                        id: 'mecef-transmission',
                        icone: LucideIcons.send,
                        libelle: 'Transmission',
                        detail: 'File d’envoi et réponses'),
                    RaccourciDef(
                        id: 'mecef-avoirs',
                        icone: LucideIcons.undo2,
                        libelle: 'Avoirs & annulations',
                        detail: 'Rectifications'),
                    RaccourciDef(
                        id: 'mecef-config',
                        icone: LucideIcons.settings,
                        libelle: 'Configuration fiscale',
                        detail: 'IFU, RCCM, numérotation'),
                  ]),
                ),
              ),
            ]);
      },
    );
  }
}

// =====================================================================================================================
// mecef-factures
// =====================================================================================================================

/// `mecef-factures` — « Factures normalisées » : le registre fiscal (ventes FV et avoirs FA), ses filtres, ses totaux et le livre des ventes. Une facture se corrige par un
/// avoir, jamais par retouche. Le hors taxes et la TVA sont ceux de la réponse de la DGI, ou « non transmis ».
class EcranMecefFactures extends StatelessWidget with EcranMaquette {
  const EcranMecefFactures({super.key});

  @override
  String get titre => 'Factures normalisées';

  @override
  String get description =>
      'Registre fiscal des factures normalisées, avec identifiant MECeF, montant déclaré et TVA collectée.';

  @override
  String get regle =>
      'Écran calculé : le registre reflète les factures émises et leur état de transmission. Une facture se corrige par un avoir, jamais par retouche — une pièce normalisée transmise à la DGI est définitive.';

  /// Les axes propres aux factures : dès que l'un d'eux est posé, les avoirs (qui ne les portent pas) sortent du registre.
  static const _axesFacture = ['assureur', 'typeVente', 'statut', 'fiscal', 'mode', 'encaisseur', 'service', 'prestation', 'groupe'];

  /// La ligne du registre pour un AVOIR : une pièce FA, au montant négatif, qui garde sa fiche d'origine.
  static Fiche _ligneAvoir(Fiche a) => {
        'id': 'FA:${a['id']}',
        'numero': a['reference'],
        'date': a['date'],
        'patient': a['patient'],
        'patientCode': a['patientCode'],
        'type': 'Avoir',
        'typeFiscal': typeFiscalAvoir,
        'montantTTC': -n(a['montant']),
        'statutMecef': a['statutMecef'],
        'numeroMecef': a['numeroMecef'],
        'codeMecefDgi': a['codeMecefDgi'],
        'nimMecef': a['nimMecef'],
        'compteursMecef': a['compteursMecef'],
        'heureMecef': a['heureMecef'],
        'qrCode': a['qrCode'],
        'avoir': a,
      };

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mag = c.magasin;
    final lecteur = lecteurFactures(mag);
    return FiltresTableauBord(
      nom: 'factures-normalisees',
      titre: 'Factures normalisées',
      ecoute: Listenable.merge([mag.collection('factures'), mag.collection('avoirs')]),
      axes: (c) {
        final registre = normalisees(c.magasin);
        final gt = groupesTaxeDuPoste(c.magasin, c.aujourdhui);
        return [
          tbTexte('numero', 'N° facture'),
          tbTexte('codeMecef', 'Code MECeF/DGI'),
          tbChoix('nim', 'NIM', 'Tous les NIM', nimsConnus(c.magasin)),
          pilChampChoix('typeFiscal', 'Type de pièce', 'Ventes (FV) et avoirs (FA)', const [typeFiscalVente, typeFiscalAvoir],
              etiquette: (v) => v == typeFiscalAvoir ? 'Avoirs (FA)' : 'Ventes (FV)'),
          ...axesFiltreFactures(c.magasin, registre, lecteur),
          tbChoix('groupe', 'Groupe de taxe', 'Tous les groupes', {for (final f in registre) ...groupesDe(f, gt.global, gt.parCategorie)}, etiquette: libelleGroupe),
        ];
      },
      construire: (context, fl, x) {
        final gt = groupesTaxeDuPoste(mag, c.aujourdhui);
        final ventes = [
          for (final f in lecteur.filtrer(normalisees(mag), filtreFacturesDe(fl)))
            if (fl['typeFiscal'] != typeFiscalAvoir &&
                fl.contient('numero', [f['numero']]) &&
                fl.contient('codeMecef', [codeMecefDe(f)]) &&
                fl.egal('nim', nimDe(f)) &&
                (fl['groupe'].isEmpty || groupesDe(f, gt.global, gt.parCategorie).contains(fl['groupe'])))
              f
        ];
        final avoirs = [
          if (fl['typeFiscal'] != typeFiscalVente && !_axesFacture.any((a) => fl[a].isNotEmpty))
            for (final a in mag.collection('avoirs').actives)
              if (fl.dansPeriode(a['date']) &&
                  fl.contient('numero', [a['reference'], a['factureNumero']]) &&
                  fl.contient('codeMecef', [codeMecefDe(a)]) &&
                  fl.egal('nim', nimDe(a)) &&
                  fl.contient('patient', [a['patient'], a['patientCode']]))
                _ligneAvoir(a)
        ];
        final rows = [...ventes, ...avoirs];
        final bases = <String, num>{};
        for (final f in ventes) {
          basesParGroupe(f, gt.global, gt.parCategorie).forEach((g, b) => bases[g] = (bases[g] ?? 0) + b);
        }
        final groupes = bases.keys.toList()..sort();
        final rendues = [
          for (final f in ventes)
            if (totauxDgiDe(f) != null) totauxDgiDe(f)!
        ];
        num somme(String champ) => ventes.fold<num>(0, (a, f) => a + n(f[champ]));
        String groupesTexte(Fiche f) => f['avoir'] != null ? '' : groupesDe(f, gt.global, gt.parCategorie).map(libelleGroupe).join(' ');
        bool vente(Fiche f) => f['avoir'] == null;

        final colonnes = <ColonneTableau>[
          colFacture(),
          ColonneTableau(cle: 'typeFiscal', libelle: 'Type', texte: typeFiscalDe, rendu: (_, f) => BadgeSigh(typeFiscalDe(f), ton: vente(f) ? TonSigh.navy : TonSigh.attention)),
          colDate(),
          ColonneTableau(cle: 'heureDgi', libelle: 'Heure DGI', sansCoupure: true, texte: (f) => heureDgiDe(f).isEmpty ? '—' : heureDgiDe(f)),
          ColonneTableau(
              cle: 'patient',
              libelle: 'Client',
              texte: (f) => '${f['patient'] ?? ''}',
              rendu: (_, f) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${f['patient'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: JetonsShell.slate800, fontSize: 14)),
                        Text('${f['patientCode'] ?? ''}',
                            style: const TextStyle(
                                fontFamily: 'LiberationMono',
                                color: JetonsShell.slate400,
                                fontSize: 12)),
                      ])),
          ColonneTableau(cle: 'assureur', libelle: 'Assureur', texte: (f) => !vente(f) ? '' : ('${f['assureur'] ?? ''}'.isEmpty ? 'Particulier' : '${f['assureur']}')),
          ColonneTableau(
              cle: 'type',
              libelle: 'Nature',
              texte: (f) => '${f['type'] ?? ''}',
              rendu: (_, f) => BadgeSigh('${f['type'] ?? ''}', ton: TonSigh.navy)),
          ColonneTableau(
              cle: 'montantTTC',
              libelle: 'Montant brut',
              droite: true,
              texte: (f) => m(f['montantTTC']),
              valeurExport: (f) => f['montantTTC'],
              rendu: (_, f) => Text(m(f['montantTTC']), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
          ColonneTableau(cle: 'groupe', libelle: 'Groupe de taxe', texte: groupesTexte),
          ColonneTableau(cle: 'htDgi', libelle: 'Hors taxes (DGI)', droite: true, texte: (f) => vente(f) ? htDgiTexte(f) : ''),
          ColonneTableau(cle: 'tvaDgi', libelle: 'TVA (DGI)', droite: true, texte: (f) => vente(f) ? tvaDgiTexte(f) : ''),
          ColonneTableau(cle: 'partAssurance', libelle: 'Part assureur', droite: true, texte: (f) => vente(f) ? m(f['partAssurance']) : '', valeurExport: (f) => vente(f) ? f['partAssurance'] : null),
          ColonneTableau(
              cle: 'partPatient', libelle: 'Part assuré', droite: true, texte: (f) => vente(f) ? m(f['partPatient'] ?? f['montantTTC']) : '', valeurExport: (f) => vente(f) ? (f['partPatient'] ?? f['montantTTC']) : null),
          ColonneTableau(cle: 'nim', libelle: 'NIM', sansCoupure: true, texte: (f) => nimDe(f).isEmpty ? '—' : nimDe(f)),
          // CHAQUE CAISSE TRANSMET (10/12/2026) : le poste qui a normalisé la pièce, avec son e-MCF (colonne NIM).
          ColonneTableau(cle: 'posteMecef', libelle: 'Normalisée sur le poste', sansCoupure: true, texte: posteNormalisationDe),
          ColonneTableau(cle: 'compteurs', libelle: 'Compteurs', sansCoupure: true, texte: (f) => compteursDe(f).isEmpty ? '—' : compteursDe(f)),
          ColonneTableau(cle: 'modes', libelle: 'Mode de règlement', texte: (f) => vente(f) ? modeDeFacture(mag, f) : ''),
          ColonneTableau(cle: 'encaissePar', libelle: 'Encaissé par', texte: (f) => vente(f) ? lecteur.caissiersDeFacture(f).map(libelleAxeFacture).join(', ') : '${(f['avoir'] as Map?)?['emisPar'] ?? ''}'),
          ColonneTableau(cle: 'service', libelle: 'Service', texte: (f) => vente(f) ? lecteur.servicesDeFacture(f).map(libelleAxeFacture).join(', ') : ''),
          colStatut(),
        ];

        // Le LIVRE DES VENTES : le registre retenu, toutes colonnes, puis sa ligne de totaux.
        void livreDesVentes() {
          final total = <String, Object?>{
            'id': 'TOTAL',
            'numero': 'TOTAL',
            'typeFiscal': '',
            'montantTTC': rows.fold<num>(0, (a, f) => a + n(f['montantTTC'])),
            'partAssurance': somme('partAssurance'),
            'partPatient': ventes.fold<num>(0, (a, f) => a + n(f['partPatient'] ?? f['montantTTC'])),
            'total': true,
          };
          exporterLignes(context, nom: 'livre-des-ventes', titre: 'Livre des ventes — factures normalisées', lignes: [...trierPar(rows, (f) => f['date']), total], colonnes: [
            ColonneTableau(cle: 'numero', libelle: 'N° facture', texte: (f) => '${f['numero'] ?? ''}'),
            ColonneTableau(cle: 'codeMecef', libelle: 'Code MECeF/DGI', texte: (f) => f['total'] == true ? '' : codeMecefDe(f)),
            for (final col in colonnes.skip(1))
              ColonneTableau(
                  cle: col.cle,
                  libelle: col.libelle,
                  droite: col.droite,
                  texte: (f) => f['total'] == true ? (const ['montantTTC', 'partAssurance', 'partPatient'].contains(col.cle) ? m(f[col.cle]) : '') : col.enTexte(f),
                  valeurExport: (f) => f['total'] == true ? (const ['montantTTC', 'partAssurance', 'partPatient'].contains(col.cle) ? f[col.cle] : null) : col.valeurExport?.call(f)),
            for (final g in groupes)
              ColonneTableau(
                  cle: 'base:$g',
                  libelle: 'Base ${libelleGroupe(g)}',
                  droite: true,
                  texte: (f) => f['total'] == true ? m(bases[g]) : (vente(f) ? m(basesParGroupe(f, gt.global, gt.parCategorie)[g] ?? 0) : ''),
                  valeurExport: (f) => f['total'] == true ? bases[g] : (vente(f) ? (basesParGroupe(f, gt.global, gt.parCategorie)[g] ?? 0) : null)),
          ]);
        }

        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: x.kpis([
                KpiSigh(
                    libelle: 'Factures normalisées',
                    valeur: nombre(ventes.length),
                    icone: LucideIcons.fileBadge),
                KpiSigh(
                    libelle: 'Normalisées',
                    valeur: nombre(ventes.where((f) => f['statutMecef'] == 'valide').length),
                    icone: LucideIcons.fileCheck2,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Montant brut',
                    valeur: money(somme('montantTTC')),
                    icone: LucideIcons.receipt,
                    indice: 'Total des pièces de vente'),
                KpiSigh(
                    libelle: 'Chiffre d’affaires',
                    valeur: money(ventes.fold<num>(0, (a, f) => a + caDe(f))),
                    icone: LucideIcons.trendingUp,
                    ton: TonSigh.info,
                    indice: 'Montant imputé (hors part du personnel)'),
                for (final g in groupes)
                  KpiSigh(libelle: 'Base ${libelleGroupe(g)}', valeur: money(bases[g]), icone: LucideIcons.layers, ton: g.isEmpty ? TonSigh.attention : TonSigh.navy),
                KpiSigh(
                    libelle: 'TVA (réponse DGI)',
                    valeur: rendues.isEmpty ? libelleNonTransmis : money(rendues.fold<num>(0, (a, t) => a + t.tva)),
                    icone: LucideIcons.landmark,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'Part assureur',
                    valeur: money(somme('partAssurance')),
                    icone: LucideIcons.shieldCheck),
                KpiSigh(
                    libelle: 'Part assuré',
                    valeur: money(ventes.fold<num>(0, (a, f) => a + n(f['partPatient'] ?? f['montantTTC']))),
                    icone: LucideIcons.user),
                KpiSigh(
                    libelle: 'Avoirs (FA)',
                    valeur: nombre(avoirs.length),
                    icone: LucideIcons.undo2,
                    indice: avoirs.isEmpty ? null : money(avoirs.fold<num>(0, (a, f) => a + n(f['montantTTC'])))),
              ])),
              const SizedBox(height: 16),
              TableauSigh(
                titre: 'Registre des factures normalisées',
                taillePage: 15,
                triInitial: 'date',
                sensInitial: 'desc',
                nomExport: 'factures-normalisees',
                lignes: rows,
                colonnesMasquees: const ['heureDgi', 'type', 'htDgi', 'tvaDgi', 'compteurs', 'modes', 'encaissePar', 'service'],
                colonnes: colonnes,
                alClicLigne: (f) {
                  if (vente(f)) afficherFicheFiscale(context, f, groupeGlobal: gt.global, parCategorie: gt.parCategorie);
                },
                actions: [
                  if (c.droit.editer)
                    BoutonSigh(
                        key: const Key('mecef:synchroniser-attente'),
                        libelle: 'Synchroniser les en attente',
                        icone: LucideIcons.refreshCw,
                        taille: TailleBouton.sm,
                        onPressed: () => relancerEnAttente(context, c)),
                  if (peutExporterTableau(c))
                    BoutonSigh(
                        key: const Key('mecef:livre-des-ventes'),
                        libelle: 'Livre des ventes',
                        icone: LucideIcons.bookOpen,
                        taille: TailleBouton.sm,
                        variante: VarianteBouton.secondaire,
                        onPressed: livreDesVentes),
                ],
                actionsLigne: (ctx, f) => vente(f)
                    ? [
                        BoutonIcone(icone: LucideIcons.eye, libelle: 'Fiche fiscale', onPressed: () => afficherFicheFiscale(ctx, f, groupeGlobal: gt.global, parCategorie: gt.parCategorie)),
                        BoutonIcone(icone: LucideIcons.printer, libelle: 'Imprimer la facture normalisée', onPressed: () => imprimerFactureNormalisee(ctx, f)),
                        BoutonIcone(icone: LucideIcons.receipt, libelle: 'Imprimer le ticket de caisse', onPressed: () => imprimerTicketFacture(ctx, f)),
                        BoutonIcone(icone: LucideIcons.fileDown, libelle: 'Télécharger le ticket (PDF)', onPressed: () => telechargerTicketFacture(ctx, f)),
                        BoutonIcone(icone: LucideIcons.qrCode, libelle: 'Vérifier le QR code', onPressed: () => verifierQrFiscal(ctx, f)),
                        // Un avoir ne rectifie qu'une pièce normalisée ; sans le droit d'écrire, la commande est absente.
                        if (c.droit.editer && f['statutMecef'] == 'valide')
                          BoutonIcone(icone: LucideIcons.undo2, libelle: 'Émettre un avoir', onPressed: () => c.aller('mecef-avoirs')),
                      ]
                    : [
                        BoutonIcone(icone: LucideIcons.receipt, libelle: 'Ticket de l’avoir', onPressed: () => imprimerTicketAvoir(ctx, (f['avoir'] as Map).cast<String, Object?>())),
                        BoutonIcone(icone: LucideIcons.qrCode, libelle: 'Vérifier le QR code', onPressed: () => verifierQrFiscal(ctx, f)),
                      ],
              ),
            ]);
      },
    );
  }
}

// =====================================================================================================================
// mecef-transmission
// =====================================================================================================================

/// `mecef-transmission` — « Transmission & réponses » : le journal de transmission est une PREUVE ; un rejet se traite en corrigeant puis en retransmettant.
class EcranMecefTransmission extends StatefulWidget with EcranMaquette {
  const EcranMecefTransmission({super.key});

  @override
  String get titre => 'Transmission & réponses';

  @override
  String get description =>
      'File d’envoi vers le dispositif fiscal, suivi des réponses, codes de retour et nouvelles tentatives.';

  @override
  String get regle =>
      'Écran calculé : le journal de transmission est une preuve. Il s’alimente des envois effectués et ne se modifie pas ; un rejet se traite en corrigeant la facture puis en retransmettant.';

  @override
  State<EcranMecefTransmission> createState() => _EtatTransmission();
}

class _EtatTransmission extends State<EcranMecefTransmission> {
  /// La file de supervision : les ventes de la caisse ET les factures à une entreprise (17/11/2026), qui suivent le MÊME circuit (en attente → certifiée / rejetée). Une facture à une
  /// entreprise porte le nom de l'acheteur à la place du patient : la colonne « Client » le lit.
  List<Fiche> _toutes(Magasin mag) => [
        ...normalisees(mag),
        for (final f in mag.collection(colFacturesTiers).actives)
          if (f['statutMecef'] != null) {...f, 'patient': f['acheteurNom']}
      ];

  /// « Normaliser » et « Corriger et retransmettre » : la NORMALISATION de la vente (E2299). Refus nommés du domaine (déjà normalisée, droit de
  /// retransmettre, acheteur, montants) ; sans appareil configuré la vente reste en attente de certification, sans numéro, et le refus
  /// `MECEF_NON_CONFIGURE` se dit.
  void _normaliser(ContexteEcran c, Fiche f, {required bool reemission}) {
    final mag = c.magasin;
    // Une facture à une entreprise suit le même circuit par SA fonction (acheteur et AIB portés par la pièce, aucun encaissement exigé, collection `facturesTiers`).
    if (f['type'] == typeFactureTiersPayeur) {
      transmettreFactureTiers(mag, '${f['id']}', role: c.role, maintenant: c.aujourdhui, fileul: ServiceInstallation.de(mag).rattache, gestes: gestesEcran(c)).then((r) {
        if (!mounted) return;
        if (!r.ecrit) {
          ToastsSigh.afficher(context, '${r.refus?.code} : ${r.refus?.motif}', type: TypeToast.erreur, detail: r.refus?.geste, duree: const Duration(seconds: 9));
        } else if (r.certifiee) {
          ToastsSigh.afficher(context, 'Facture à une entreprise certifiée.', type: TypeToast.succes, detail: '${r.fiche?['numeroMecef']}', annuler: r.annuler);
        } else {
          ToastsSigh.afficher(context, '${r.refus?.code} : ${r.refus?.motif}', type: r.enAttente ? TypeToast.attention : TypeToast.erreur, detail: r.refus?.geste, duree: const Duration(seconds: 9));
        }
        setState(() {});
      });
      return;
    }
    final refus = refusRetransmission(f, c.role, gestes: gestesEcran(c));
    if (refus != null) {
      ToastsSigh.afficher(context, '${refus.code} : ${refus.motif}',
          type: TypeToast.erreur,
          detail: refus.geste,
          duree: const Duration(seconds: 9));
      return;
    }
    final col = mag.collection('factures');
    final annulations = <VoidCallback>[];
    if (f['statutMecef'] != 'en_attente') {
      annulations.add(col.mettreAJour(
          f['id'], {'retransmissions': (n(f['retransmissions']).toInt()) + 1}));
    }
    final r = normaliserVente(mag, '${f['id']}', maintenant: c.aujourdhui);
    // e-MECeF configuré : la transmission à la DGI est lancée (deux temps, en arrière-plan) ; elle se dit, elle ne s'annule pas.
    if (r.code == 'MECEF_TRANSMISSION_EN_COURS') {
      setState(() {});
      ToastsSigh.afficher(context, 'Transmission à la DGI en cours.', type: TypeToast.info, detail: r.motif, duree: const Duration(seconds: 6));
      return;
    }
    if (!r.ok) {
      for (final u in annulations.reversed) {
        u();
      }
      // Un refus des montants a écrit la pièce « refusée » : la retransmission compte, le refus se dit.
      ToastsSigh.afficher(context, '${r.code} : ${r.motif}',
          type: TypeToast.erreur,
          detail: r.geste,
          duree: const Duration(seconds: 9));
      setState(() {});
      return;
    }
    annulations.add(r.annuler);
    if (reemission) annulations.add(col.mettreAJour(f['id'], {'reemise': true}));
    setState(() {});
    ToastsSigh.afficher(
        context,
        reemission ? 'Facture retransmise et normalisée.' : 'Facture normalisée.',
        type: TypeToast.succes,
        detail: r.numero,
        annuler: () {
          for (final u in annulations.reversed) {
            u();
          }
          setState(() {});
        });
  }

  /// Le code de retour tel que la pièce le porte : aucun code n'est supposé (« — » quand le dispositif n'en a rendu aucun).
  static String _code(Fiche f) => '${f['codeRetour'] ?? ''}'.trim().isEmpty ? '—' : '${f['codeRetour']}'.trim();

  /// Les colonnes de la transmission communes aux quatre onglets : statut HTTP, NIM, nombre de tentatives.
  List<ColonneTableau> _colonnesTransmission() => [
        ColonneTableau(cle: 'statutHttp', libelle: 'Statut HTTP', sansCoupure: true, texte: (f) => statutHttpDe(f).isEmpty ? '—' : statutHttpDe(f)),
        ColonneTableau(cle: 'nim', libelle: 'NIM', sansCoupure: true, texte: (f) => nimDe(f).isEmpty ? '—' : nimDe(f)),
        ColonneTableau(cle: 'tentatives', libelle: 'Tentatives', droite: true, valeur: tentativesDe, texte: (f) => '${tentativesDe(f)}'),
      ];

  Widget _inspecter(BuildContext ctx, Fiche f) => BoutonIcone(icone: LucideIcons.fileJson, libelle: 'Inspecter', onPressed: () => inspecterTransmission(ctx, f));

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mag = c.magasin;
    return FiltresTableauBord(
      nom: 'transmissions-fiscales',
      titre: 'Transmission & réponses',
      ecoute: Listenable.merge([mag.collection('factures'), mag.collection(colFacturesTiers)]),
      axes: (c) {
        final file = _toutes(c.magasin);
        return [
          pilChampChoix('etat', 'Statut de la transmission', 'Tous les statuts', [for (final e in etatsTransmission) e.$1], etiquette: libelleEtatTransmission),
          tbChoix('codeRetour', 'Code d’erreur', 'Tous les codes', tbDistincts(file.where((f) => f['statutMecef'] != 'valide'), 'codeRetour')),
          tbChoix('nim', 'NIM', 'Tous les NIM', nimsConnus(c.magasin)),
          tbTexte('numero', 'N° facture'),
        ];
      },
      construire: (context, fl, x) {
        final file = [
          for (final f in _toutes(mag))
            if (fl.dansPeriode(f['date']) &&
                fl.egal('etat', etatTransmissionDe(f)) &&
                fl.egal('codeRetour', f['codeRetour']) &&
                fl.egal('nim', nimDe(f)) &&
                fl.contient('numero', [f['numero']]))
              f
        ];
        List<Fiche> par(String s) => file.where((f) => f['statutMecef'] == s).toList();
        final att = par('en_attente'), rej = par('rejete'), ver = [...par('a_verifier'), ...par('expiree')], val = par('valide');
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KpiGrilleSigh(kpis: x.kpis([
            KpiSigh(
                libelle: 'En attente d’envoi',
                valeur: nombre(att.length),
                icone: LucideIcons.clock,
                ton: TonSigh.attention),
            KpiSigh(
                libelle: 'À vérifier',
                valeur: nombre(par('a_verifier').length),
                icone: LucideIcons.circleHelp,
                ton: TonSigh.attention),
            KpiSigh(
                libelle: 'Transmissions réussies',
                valeur: nombre(val.length),
                icone: LucideIcons.circleCheck,
                ton: TonSigh.succes),
            KpiSigh(
                libelle: 'Refusées à corriger',
                valeur: nombre(rej.length),
                icone: LucideIcons.fileX,
                ton: TonSigh.danger),
          ])),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (c.droit.editer)
              BoutonSigh(
                  key: const Key('mecef:relancer-tout'),
                  libelle: 'Relancer tout',
                  icone: LucideIcons.refreshCw,
                  onPressed: () => relancerEnAttente(context, c, apres: () {
                        if (mounted) setState(() {});
                      })),
            lienVers('Journal des transactions', () => c.aller('mecef-journal')),
          ]),
          const SizedBox(height: 16),
          OngletsSigh(onglets: [
            OngletDef(
                id: 'attente',
                libelle: 'En attente',
                compte: att.length,
                construire: (ctx) => TableauSigh(
                      lignes: att,
                      taillePage: 12,
                      triInitial: 'date',
                      sensInitial: 'desc',
                      nomExport: 'mecef-en-attente',
                      messageVide: 'Aucune facture en attente de transmission.',
                      colonnes: [
                        colFacture(),
                        colDate(),
                        const ColonneTableau(cle: 'patient', libelle: 'Client'),
                        colMontantTtc(),
                        ColonneTableau(cle: 'codeRetour', libelle: 'Code de retour', texte: _code),
                        ..._colonnesTransmission(),
                        colStatut(),
                      ],
                      actionsLigne: (ctx, f) => [
                        _inspecter(ctx, f),
                        if (c.droit.editer)
                          BoutonSigh(
                              libelle: 'Normaliser (retransmettre)',
                              icone: LucideIcons.send,
                              taille: TailleBouton.sm,
                              onPressed: () => _normaliser(c, f, reemission: false))
                      ],
                    )),
            OngletDef(
                id: 'rejets',
                libelle: 'Rejets',
                compte: rej.length,
                construire: (ctx) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (rej.isNotEmpty) ...[
                            const NoteSigh(
                                'Chaque rejet doit être corrigé puis réémis. Le code de retour du dispositif fiscal précise la nature de l’anomalie.',
                                ton: TonSigh.danger,
                                icone: LucideIcons.fileX),
                            const SizedBox(height: 12),
                          ],
                          TableauSigh(
                            lignes: rej,
                            taillePage: 12,
                            triInitial: 'date',
                            sensInitial: 'desc',
                            nomExport: 'mecef-refusees',
                            messageVide: 'Aucune facture refusée à traiter.',
                            colonnes: [
                              colFacture(),
                              colDate(),
                              const ColonneTableau(cle: 'patient', libelle: 'Client'),
                              colMontantTtc(),
                              ColonneTableau(
                                  cle: 'codeRetour',
                                  libelle: 'Code de retour',
                                  texte: _code,
                                  rendu: (_, f) {
                                    final code = codesRejet
                                        .where((x) => x.$1 == f['codeRetour'])
                                        .firstOrNull;
                                    return Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(_code(f),
                                              style: const TextStyle(
                                                  fontFamily: 'LiberationMono',
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: JetonsShell.danger700)),
                                          Text(code?.$2 ?? '${f['motifRefusMecef'] ?? 'Anomalie non qualifiée'}',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: JetonsShell.slate500)),
                                        ]);
                                  }),
                              ..._colonnesTransmission(),
                            ],
                            actionsLigne: (ctx, f) => [
                              _inspecter(ctx, f),
                              if (c.droit.editer)
                                BoutonSigh(
                                    libelle: 'Corriger et retransmettre',
                                    icone: LucideIcons.repeat,
                                    taille: TailleBouton.sm,
                                    variante: VarianteBouton.secondaire,
                                    onPressed: () =>
                                        _normaliser(c, f, reemission: true))
                            ],
                          ),
                        ])),
            OngletDef(
                id: 'averifier',
                libelle: 'À vérifier',
                compte: ver.length,
                construire: (ctx) => TableauSigh(
                      lignes: ver,
                      taillePage: 12,
                      triInitial: 'date',
                      sensInitial: 'desc',
                      nomExport: 'mecef-a-verifier',
                      messageVide: 'Aucune vente à vérifier ni expirée.',
                      colonnes: [
                        colFacture(),
                        colDate(),
                        const ColonneTableau(cle: 'patient', libelle: 'Client'),
                        colMontantTtc(),
                        colStatut(),
                        ColonneTableau(
                            cle: 'codeRetour',
                            libelle: 'Motif',
                            texte: (f) =>
                                '${f['codeRetour'] ?? ''}${f['motifRefusMecef'] != null ? ' : ${f['motifRefusMecef']}' : ''}',
                            rendu: (_, f) => Text(
                                '${f['codeRetour'] ?? ''}${f['motifRefusMecef'] != null ? ' : ${f['motifRefusMecef']}' : ''}',
                                style: const TextStyle(
                                    fontSize: 12, color: JetonsShell.slate600))),
                        ..._colonnesTransmission(),
                      ],
                      // Une vente EXPIRÉE se renormalise ; une vente À VÉRIFIER se reprend sans doubler : la reprise lit l'appareil, et ce poste n'a
                      // aucun appareil branché (journal des émissions de la maquette non porté). La commande est ABSENTE, pas grisée.
                      actionsLigne: (ctx, f) => [
                        _inspecter(ctx, f),
                        if (c.droit.editer && f['statutMecef'] == 'expiree')
                          BoutonSigh(
                              libelle: 'Renormaliser',
                              icone: LucideIcons.repeat,
                              taille: TailleBouton.sm,
                              variante: VarianteBouton.secondaire,
                              onPressed: () => _normaliser(c, f, reemission: false))
                      ],
                    )),
            OngletDef(
                id: 'validees',
                libelle: 'Transmissions réussies',
                compte: val.length,
                construire: (ctx) => TableauSigh(
                      lignes: val,
                      taillePage: 12,
                      triInitial: 'date',
                      sensInitial: 'desc',
                      nomExport: 'mecef-validees',
                      colonnes: [
                        colFacture(),
                        colDate(),
                        const ColonneTableau(cle: 'patient', libelle: 'Client'),
                        colMontantTtc(),
                        ColonneTableau(
                            cle: 'codeRetour',
                            libelle: 'Réponse',
                            texte: _code,
                            rendu: (_, f) => BadgeSigh(_code(f), ton: _code(f) == '—' ? TonSigh.neutre : TonSigh.succes)),
                        ..._colonnesTransmission(),
                      ],
                      actionsLigne: (ctx, f) => [_inspecter(ctx, f)],
                    )),
          ]),
        ]);
      },
    );
  }
}

// =====================================================================================================================
// mecef-avoirs
// =====================================================================================================================

/// `mecef-avoirs` — « Avoirs & annulations » : une facture normalisée transmise ne se supprime pas, sa rectification passe par un avoir. Un avoir n'est dit « certifié » que
/// s'il porte un code MECeF/DGI ; sans code il est « en attente de certification », jamais « transmis ».
class EcranMecefAvoirs extends StatelessWidget with EcranMaquette {
  const EcranMecefAvoirs({super.key});

  @override
  String get titre => 'Avoirs & annulations';

  @override
  String get description =>
      'Émission des avoirs rectificatifs et suivi des factures annulées auprès de l’administration fiscale.';

  @override
  String get regle =>
      'Une facture normalisée transmise ne peut être supprimée : sa rectification passe obligatoirement par l’émission d’un avoir.';

  static Fiche? _origine(Magasin mag, Fiche a) =>
      a['factureId'] == null ? null : (mag.collection('factures').parId(a['factureId']) ?? mag.collection(colFacturesTiers).parId(a['factureId']));

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mag = c.magasin;
    final col = mag.collection('avoirs');
    final colTiers = mag.collection(colAvoirsTiersAncienne);
    return ListenableBuilder(
      listenable: Listenable.merge([col, colTiers, mag.collection('factures')]),
      builder: (context, _) {
        // Le registre fiscal des avoirs : ceux de la caisse ET ceux des factures à une entreprise (même série de numéros, même circuit de régularisation).
        final rows = [...col.actives, ...colTiers.actives];
        final annulees = mag
            .collection('factures')
            .actives
            .where((f) => f['annulee'] == true)
            .length;
        final certifies = rows.where(avoirCertifie).length;
        Widget mono(String t, {Color? couleur, FontWeight? poids}) =>
            Text(t, style: TextStyle(fontFamily: 'LiberationMono', fontSize: 12, color: couleur ?? JetonsShell.slate900, fontWeight: poids));
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Avoirs émis',
                    valeur: nombre(rows.length),
                    icone: LucideIcons.undo2),
                KpiSigh(
                    libelle: 'Montant des avoirs',
                    valeur: money(rows.fold<num>(0, (a, r) => a + n(r['montant']))),
                    icone: LucideIcons.wallet,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'Avoirs certifiés',
                    valeur: nombre(certifies),
                    icone: LucideIcons.fileCheck2,
                    ton: TonSigh.succes,
                    indice: '${nombre(rows.length - certifies)} sans code MECeF/DGI'),
                KpiSigh(
                    libelle: 'Factures annulées',
                    valeur: nombre(annulees),
                    icone: LucideIcons.fileX,
                    ton: TonSigh.danger),
              ]),
              const SizedBox(height: 16),
              TableauSigh(
                titre: 'Registre des avoirs',
                taillePage: 12,
                triInitial: 'date',
                sensInitial: 'desc',
                nomExport: 'avoirs-mecef',
                messageVide: 'Aucun avoir émis.',
                indiceVide: 'Un avoir rectifie une facture normalisée déjà transmise.',
                lignes: rows,
                colonnesMasquees: const ['motif'],
                colonnes: [
                  ColonneTableau(
                      cle: 'reference',
                      libelle: 'N° avoir',
                      sansCoupure: true,
                      texte: (a) => '${a['reference']}',
                      rendu: (_, a) => mono('${a['reference']}', poids: FontWeight.w600)),
                  ColonneTableau(
                      cle: 'numeroMecef',
                      libelle: 'Code MECeF de l’avoir',
                      sansCoupure: true,
                      texte: (a) => codeMecefDe(a).isEmpty ? 'Non attribué' : numeroMecefAffiche(a),
                      rendu: (_, a) => codeMecefDe(a).isEmpty
                          ? const Text('Non attribué', style: TextStyle(color: JetonsShell.warning600, fontSize: 12))
                          : mono(numeroMecefAffiche(a), couleur: JetonsShell.slate500)),
                  ColonneTableau(
                      cle: 'date',
                      libelle: 'Date',
                      sansCoupure: true,
                      texte: (a) => dateDe(a['date'])),
                  ColonneTableau(
                      cle: 'factureNumero',
                      libelle: 'Facture d’origine',
                      sansCoupure: true,
                      texte: (a) => '${a['factureNumero'] ?? ''}',
                      rendu: (_, a) => mono('${a['factureNumero'] ?? ''}')),
                  ColonneTableau(
                      cle: 'codeOrigine',
                      libelle: 'Code MECeF d’origine',
                      sansCoupure: true,
                      texte: (a) {
                        final o = _origine(mag, a);
                        return o == null || codeMecefDe(o).isEmpty ? '—' : numeroMecefAffiche(o);
                      }),
                  const ColonneTableau(cle: 'patient', libelle: 'Client'),
                  ColonneTableau(
                      cle: 'montant',
                      libelle: 'Montant',
                      droite: true,
                      texte: (a) => m(a['montant']),
                      rendu: (_, a) => Text('− ${m(a['montant'])}',
                          style: const TextStyle(
                              color: JetonsShell.danger600,
                              fontSize: 14,
                              fontWeight: FontWeight.w600))),
                  ColonneTableau(
                      cle: 'partAssureurAnnulee',
                      libelle: 'Part assureur annulée',
                      droite: true,
                      valeur: (a) => partsAvoir(a, _origine(mag, a)).assureur,
                      texte: (a) => m(partsAvoir(a, _origine(mag, a)).assureur)),
                  ColonneTableau(
                      cle: 'partAssureRemboursee',
                      libelle: 'Part assuré remboursée / créditée',
                      droite: true,
                      valeur: (a) => partsAvoir(a, _origine(mag, a)).assure,
                      texte: (a) => m(partsAvoir(a, _origine(mag, a)).assure)),
                  const ColonneTableau(cle: 'motif', libelle: 'Motif'),
                  ColonneTableau(cle: 'emisPar', libelle: 'Auteur', texte: (a) => '${a['emisPar'] ?? a['utilisateur'] ?? ''}'),
                  ColonneTableau(
                      cle: 'statutMecef',
                      libelle: 'Statut',
                      texte: etatAvoir,
                      rendu: (_, a) => BadgeSigh(etatAvoir(a), ton: avoirCertifie(a) ? TonSigh.succes : (a['statutMecef'] == 'rejete' ? TonSigh.danger : TonSigh.attention))),
                ],
                actionsLigne: (ctx, a) => [
                  BoutonIcone(
                      icone: LucideIcons.printer,
                      libelle: 'Imprimer l’avoir',
                      onPressed: () => _imprimer(ctx, a)),
                  BoutonIcone(icone: LucideIcons.receipt, libelle: 'Ticket de l’avoir', onPressed: () => imprimerTicketAvoir(ctx, a)),
                  BoutonIcone(icone: LucideIcons.fileDown, libelle: 'Télécharger le ticket de l’avoir (PDF)', onPressed: () => telechargerTicketAvoir(ctx, a)),
                  if (_origine(mag, a) != null)
                    BoutonIcone(icone: LucideIcons.fileSearch, libelle: 'Voir la facture d’origine', onPressed: () => afficherFicheFiscale(ctx, _origine(mag, a)!)),
                ],
                actions: [
                  if (c.droit.editer)
                    BoutonSigh(
                        libelle: 'Émettre un avoir',
                        icone: LucideIcons.plus,
                        taille: TailleBouton.sm,
                        onPressed: () => _ouvrir(context, c)),
                ],
              ),
            ]);
      },
    );
  }

  void _imprimer(BuildContext ctx, Fiche a) {
    final c = ContexteEcran.of(ctx);
    final origine = _origine(c.magasin, a);
    final parts = partsAvoir(a, origine);
    final codeOrigine = origine == null ? '' : codeMecefDe(origine);
    afficherApercu(
        ctx,
        PieceA4(
          titre: 'Avoir sur facture normalisée',
          sousTitre: '${a['reference']} — rectifie la facture ${a['factureNumero']}',
          reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          cartouche: [
            ('N° avoir', '${a['reference']}'),
            ('Code MECeF/DGI de l’avoir', codeMecefDe(a).isEmpty ? 'Non attribué' : numeroMecefAffiche(a)),
            ('Date', dateDe(a['date'])),
            ('Facture d’origine', '${a['factureNumero']}'),
            ('Code MECeF/DGI d’origine', codeOrigine.isEmpty ? '—' : numeroMecefAffiche(origine!)),
            ('Client', '${a['patient'] ?? ''}'),
            ('Motif', '${a['motif'] ?? ''}'),
            ('Émis par', '${a['emisPar'] ?? a['utilisateur'] ?? ''}'),
          ],
          blocs: [
            BlocTableau(TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Rubrique', valeur: (r) => r['k']),
              ColonneEtat(libelle: 'Montant', valeur: (r) => r['v'], droite: true),
            ], lignes: [
              {'k': 'Part de l’assureur annulée${parts.prorata ? ' (au prorata de la facture)' : ''}', 'v': '− ${m(parts.assureur)}'},
              {'k': 'Part de l’assuré remboursée ou créditée${parts.prorata ? ' (au prorata de la facture)' : ''}', 'v': '− ${m(parts.assure)}'},
              {'k': 'TOTAL DE L’AVOIR', 'v': '− ${m(a['montant'])}'},
            ])),
            BlocTexte(
                'Motif de la rectification : ${a['motif']}${'${a['observations'] ?? ''}'.isNotEmpty ? ' — ${a['observations']}' : ''}'),
            // Un avoir sans code n'est pas dit « transmis » : la pièce dit son état réel.
            BlocTexte(
                avoirCertifie(a)
                    ? 'Le présent avoir rectifie la facture normalisée ${a['factureNumero']}. Il est certifié par le dispositif de facturation électronique sous le code ${codeMecefDe(a)}.'
                    : 'Le présent avoir rectifie la facture normalisée ${a['factureNumero']}. Il n’a pas encore de code MECeF/DGI : c’est un avoir pro-forma.',
                italique: true),
          ],
          signatures: const [
            Signature('Le Comptable', qualite: PaiQualite.comptable),
            Signature('La Direction', qualite: PaiQualite.daf),
          ],
        ));
  }

  void _ouvrir(BuildContext ctx, ContexteEcran c) {
    final mag = c.magasin;
    final valides = trierPar(
            normalisees(mag).where((f) => f['statutMecef'] == 'valide').toList(),
            (f) => f['date'],
            descendant: true)
        .take(200)
        .toList();
    if (valides.isEmpty) {
      ToastsSigh.afficher(ctx, 'Aucune facture validée à rectifier.',
          type: TypeToast.attention);
      return;
    }
    final f = ControleurFormulaire([
      ChampDef(
          nom: 'factureId',
          libelle: 'Facture à rectifier',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          recherche: true,
          options: [
            for (final x in valides)
              OptionChamp('${x['id']}',
                  '${x['numero']} — ${x['patient']} — ${money(x['montantTTC'])}')
          ]),
      const ChampDef(
          nom: 'date',
          libelle: 'Date de l’avoir',
          type: TypeChamp.date,
          requis: true),
      const ChampDef(
          nom: 'montant',
          libelle: 'Montant de l’avoir (FCFA)',
          type: TypeChamp.nombre,
          requis: true),
      ChampDef(
          nom: 'motif',
          libelle: 'Motif de la rectification',
          type: TypeChamp.select,
          requis: true,
          options: [for (final x in motifsAvoirMecef) OptionChamp(x)]),
      const ChampDef(
          nom: 'observations',
          libelle: 'Observations',
          type: TypeChamp.textarea,
          col: ColChamp.plein,
          lignes: 2),
    ], {
      'date': iso(c.aujourdhui)
    });
    afficherModale<void>(ctx,
        titre: 'Émettre un avoir',
        sousTitre: 'Rectification d’une facture normalisée transmise',
        taille: TailleModale.lg,
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(
                  libelle: 'Annuler',
                  variante: VarianteBouton.secondaire,
                  onPressed: fermer),
              BoutonSigh(
                  libelle: 'Émettre l’avoir',
                  icone: LucideIcons.undo2,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) {
                      ToastsSigh.afficher(
                          ctx, 'Le formulaire comporte des erreurs.',
                          type: TypeToast.erreur);
                      return;
                    }
                    final fac = valides
                        .where((x) => '${x['id']}' == '${v['factureId']}')
                        .firstOrNull;
                    // B10 : l'avoir MECeF APPELLE le moteur unique (plafond cumulé, montant > 0, ligne nommée, contre-passation) ;
                    // la certification en est la SUITE : le moteur écrit la pièce, le dispositif lui pose son code.
                    final AvoirMecefEmis a;
                    final idAvoir = idAvoirSuivant(mag);
                    try {
                      a = avoirMecef(
                          facture: fac,
                          saisie: v,
                          avoirs: mag.collection('avoirs').actives,
                          facturesMere: mag.collection('facturesMere').actives,
                          idAvoir: idAvoir,
                          jour: iso(c.aujourdhui),
                          utilisateur: acteur(c).nom,
                          compteCreance: SessionCaissePoste.comptes(mag, c.aujourdhui).creditPatient);
                    } on RefusAvoirMecef catch (e) {
                      ToastsSigh.afficher(ctx, 'Avoir refusé.',
                          type: TypeToast.erreur,
                          detail: e.motif,
                          duree: const Duration(seconds: 9));
                      return;
                    }
                    // Lot L3 : sans adaptateur configuré, l'avoir est ÉMIS (la pièce existe, la contre-passation est écrite) mais n'a AUCUN numéro fiscal.
                    final ad = adaptateurDuPoste(mag, c.aujourdhui);
                    final refus = ad.refus;
                    final ecrit = ecrireAvoirEmis(mag, fac!, a.emission, idAvoir);
                    // L'AVOIR EST RÉELLEMENT TRANSMIS (Direction, 06/12/2026) : en mode e-MECeF le moteur l'envoie comme facture d'avoir et écrit le journal fiscal ; sinon aucun
                    // appareil ne l'émet, il reste « en attente » et le journal fiscal le dit (jamais « transmis » sans code).
                    if (modeMecefDuPoste(mag, c.aujourdhui) == 'emecef') {
                      unawaited(transmettreAvoirEmecef(mag, idAvoir, maintenant: c.aujourdhui));
                    } else {
                      journaliserEvenementFiscal(mag,
                          type: jfAvoir,
                          facture: '${ecrit.fiche['reference'] ?? idAvoir}',
                          resultat: 'en attente : ${refus?.code ?? 'appareil'}',
                          detail: 'Avoir de ${fac['numero']}. ${refus?.motif ?? ''}'.trim(),
                          maintenant: c.aujourdhui);
                    }
                    fermer();
                    if (refus == null) {
                      ToastsSigh.afficher(ctx,
                          'Avoir ${a.fiche['reference']} émis.',
                          type: TypeToast.succes, annuler: () {
                        for (final u in ecrit.annulations.reversed) {
                          u();
                        }
                      });
                    } else {
                      ToastsSigh.afficher(ctx,
                          'Avoir ${a.fiche['reference']} émis (pro-forma).',
                          type: TypeToast.attention,
                          detail: '${refus.code} : ${refus.motif} ${refus.geste}',
                          duree: const Duration(seconds: 9),
                          annuler: () {
                        for (final u in ecrit.annulations.reversed) {
                          u();
                        }
                      });
                    }
                    _imprimer(ctx, ecrit.fiche);
                  }),
            ]);
  }
}

// =====================================================================================================================
// mecef-journal
// =====================================================================================================================

/// `mecef-journal` — « Journal des transactions fiscales » : lecture seule et IMMUABLE. Il LIT le journal fiscal (inaltérable, à la seconde) et les éditions de ticket du
/// journal d'audit ; aucune ligne n'est recalculée depuis les factures.
class EcranMecefJournal extends StatelessWidget with EcranMaquette {
  const EcranMecefJournal({super.key});

  @override
  String get titre => 'Journal des transactions fiscales';

  @override
  String get description =>
      'Historique horodaté des transmissions, réponses du dispositif et codes de retour.';

  @override
  String get regle =>
      'Écran en lecture seule. Le journal des transactions fiscales est immuable : chaque ligne est écrite au moment de l’événement et ne se modifie ni ne s’archive. Une facture erronée se corrige par un avoir, jamais par modification.';

  /// « 8:5 » ou « 08h05 » → « 08:05 » ; vide si l'heure saisie n'est pas lisible (le filtre ne joue alors pas).
  static String _heure(String saisie) {
    final x = RegExp(r'^(\d{1,2})\s*[:hH]\s*(\d{1,2})?$').firstMatch(saisie.trim());
    if (x == null) return '';
    return '${x[1]!.padLeft(2, '0')}:${(x[2] ?? '0').padLeft(2, '0')}';
  }

  static String _horodatage(Object? v) {
    final s = '${v ?? ''}';
    final d = DateTime.tryParse(s);
    return d == null ? s : '${dateFR(d)} ${s.length >= 19 ? s.substring(11, 19) : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mag = c.magasin;
    return FiltresTableauBord(
      nom: 'journal-fiscal',
      titre: 'Journal des transactions fiscales',
      ecoute: Listenable.merge([journalFiscal(mag), mag.collection('audit')]),
      axes: (c) {
        final lignes = lignesJournalTransactions(c.magasin);
        return [
          tbTexte('heureDe', 'Heure de début (HH:MM)'),
          tbTexte('heureA', 'Heure de fin (HH:MM)'),
          pilChampChoix('type', 'Type d’événement', 'Tous les types', libellesTypesJournal.keys.toList(), etiquette: (v) => libellesTypesJournal[v] ?? v),
          tbChoix('utilisateur', 'Utilisateur', 'Tous les utilisateurs', tbDistincts(lignes, 'utilisateur')),
          tbTexte('facture', 'Facture ou avoir'),
          tbChoix('nim', 'NIM', 'Tous les NIM', nimsConnus(c.magasin)),
        ];
      },
      construire: (context, fl, x) {
        final de = _heure(fl['heureDe']), a = _heure(fl['heureA']);
        bool dansHeures(Fiche r) {
          final s = '${r['dateHeure'] ?? ''}';
          final h = s.length >= 16 ? s.substring(11, 16) : '';
          return (de.isEmpty || (h.isNotEmpty && h.compareTo(de) >= 0)) && (a.isEmpty || (h.isNotEmpty && h.compareTo(a) <= 0));
        }

        final rows = [
          for (final r in lignesJournalTransactions(mag))
            if (fl.dansPeriode('${r['dateHeure'] ?? ''}'.length >= 10 ? '${r['dateHeure']}'.substring(0, 10) : null) &&
                dansHeures(r) &&
                fl.egal('type', r['type']) &&
                fl.egal('utilisateur', r['utilisateur']) &&
                fl.contient('facture', [r['facture']]) &&
                fl.egal('nim', r['nim']))
              r
        ];
        int nb(Set<String> types) => rows.where((r) => types.contains(r['type'])).length;
        final colonnes = <ColonneTableau>[
          ColonneTableau(cle: 'dateHeure', libelle: 'Horodatage', sansCoupure: true, texte: (r) => _horodatage(r['dateHeure'])),
          ColonneTableau(
              cle: 'type',
              libelle: 'Action',
              texte: (r) => libellesTypesJournal['${r['type']}'] ?? '${r['type']}',
              rendu: (_, r) => BadgeSigh(libellesTypesJournal['${r['type']}'] ?? '${r['type']}',
                  ton: r['type'] == jfRejet ? TonSigh.danger : (r['type'] == jfValidationDgi ? TonSigh.succes : (r['type'] == jfRetransmission ? TonSigh.attention : TonSigh.navy)))),
          const ColonneTableau(cle: 'utilisateur', libelle: 'Utilisateur'),
          const ColonneTableau(cle: 'poste', libelle: 'Poste'),
          ColonneTableau(
              cle: 'facture',
              libelle: 'Référence',
              sansCoupure: true,
              texte: (r) => '${r['facture'] ?? '—'}',
              rendu: (_, r) => Text('${r['facture'] ?? '—'}', style: const TextStyle(fontFamily: 'LiberationMono', fontSize: 12))),
          ColonneTableau(
              cle: 'codeMecef',
              libelle: 'Code MECeF/DGI',
              sansCoupure: true,
              texte: (r) => '${r['codeMecef'] ?? '—'}',
              rendu: (_, r) => Text('${r['codeMecef'] ?? '—'}', style: const TextStyle(fontFamily: 'LiberationMono', fontSize: 12, color: JetonsShell.slate500))),
          ColonneTableau(cle: 'nim', libelle: 'NIM', sansCoupure: true, texte: (r) => '${r['nim'] ?? '—'}'),
          ColonneTableau(cle: 'resultat', libelle: 'Résultat', texte: (r) => '${r['resultat'] ?? '—'}'),
          ColonneTableau(cle: 'detail', libelle: 'Détail', texte: (r) => '${r['detail'] ?? ''}'),
        ];
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: x.kpis([
                KpiSigh(
                    libelle: 'Transactions enregistrées',
                    valeur: nombre(rows.length),
                    icone: LucideIcons.scrollText),
                KpiSigh(
                    libelle: 'Validations de la DGI',
                    valeur: nombre(nb({jfValidationDgi})),
                    icone: LucideIcons.circleCheck,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Rejets',
                    valeur: nombre(nb({jfRejet})),
                    icone: LucideIcons.circleX,
                    ton: TonSigh.danger),
                KpiSigh(
                    libelle: 'Retransmissions',
                    valeur: nombre(nb({jfRetransmission})),
                    icone: LucideIcons.repeat,
                    ton: TonSigh.attention),
              ])),
              // Quatre cartes au plus (Direction, 07/12/2026) : les éditions et duplicatas de ticket se lisent ici, et au journal (filtre par type).
              SyntheseSigh(elements: () {
                final v = nombre(nb({jtEditionTicket, jtDuplicataTicket}));
                x.ligne('Indicateur', 'Éditions et duplicatas de ticket', v);
                return [('Éditions et duplicatas de ticket', v)];
              }()),
              const SizedBox(height: 16),
              TableauSigh(
                titre: 'Journal fiscal',
                taillePage: 20,
                nomExport: 'journal-fiscal',
                messageVide: 'Aucun événement fiscal sur le filtre.',
                indiceVide: 'Le journal s’écrit à chaque demande de signature, validation, rejet, retransmission, avoir, changement de NIM et édition de ticket.',
                proposerImport: false,
                lignes: rows,
                colonnes: colonnes,
                actions: [
                  if (peutImprimerTableau(c))
                    BoutonSigh(
                        key: const Key('mecef:journal-pdf'),
                        libelle: 'Exporter en PDF',
                        icone: LucideIcons.fileText,
                        taille: TailleBouton.sm,
                        variante: VarianteBouton.secondaire,
                        onPressed: () => imprimerLignes(context, titre: 'Journal des transactions fiscales', colonnes: colonnes, lignes: rows, filtres: fl.enForce())),
                ],
              ),
            ]);
      },
    );
  }
}

// =====================================================================================================================
// mecef-config
// =====================================================================================================================

/// `mecef-config` — « Configuration fiscale » : identifiants légaux, numérotation, régime de TVA, transmission. SIMULATION : l'enregistrement est
/// journalisé mais n'est pas relu par les écrans (écart E13) — les taux restent ceux du référentiel.
class EcranMecefConfig extends StatefulWidget with EcranMaquette {
  const EcranMecefConfig({super.key, this.restreint = false});

  /// « Boîtier de ce poste » (Direction, 26/11/2026) : la même carte du boîtier, de l'imprimante et du mode, SANS la configuration fiscale, pour le poste de caisse où le boîtier est branché.
  final bool restreint;

  @override
  String get titre => restreint ? 'Boîtier de ce poste' : 'Configuration fiscale';

  @override
  String get description => restreint
      ? 'Tester le boîtier de certification branché à ce poste de caisse, et lire l’état de la liaison et de l’imprimante.'
      : 'Paramètres d’émission : identifiants légaux, numérotation, taux de TVA et préfixes.';

  @override
  String get regle => restreint
      ? ''
      : 'Ces paramètres alimentent automatiquement toutes les factures normalisées : ils ne doivent jamais être saisis facture par facture.';

  @override
  State<EcranMecefConfig> createState() => _EtatConfig();
}

class _EtatConfig extends State<EcranMecefConfig> {
  ControleurFormulaire? _f;
  ControleurFormulaire? _mode;
  ControleurFormulaire? _emecef;
  ControleurFormulaire? _imprimante;
  ControleurFormulaire? _liaison;
  ResultatTestBoitier? _dernierTest;
  List<String>? _portsDetectes;
  List<ImprimanteSysteme>? _imprimantesDetectees;
  bool _detectionImprimantes = false;
  bool _testEnCours = false;
  bool _pret = false;

  @override
  void dispose() {
    _f?.dispose();
    _mode?.dispose();
    _emecef?.dispose();
    _imprimante?.dispose();
    _liaison?.dispose();
    super.dispose();
  }

  /// Lit les imprimantes installées sur CE poste (Direction, 04/12/2026) et refait la liste du formulaire de l'imprimante de caisse.
  Future<void> _detecterImprimantes() async {
    _detectionImprimantes = true;
    final trouvees = await detecterImprimantes();
    if (!mounted) return;
    setState(() {
      _imprimantesDetectees = trouvees;
      _detectionImprimantes = false;
      _imprimante?.dispose();
      _imprimante = null;
    });
  }

  /// LA LIAISON USB DU BOÎTIER (Direction, 24/11/2026 : le CC300 se branche en USB ; l'adresse ou le port se règlent à l'installation, jamais en dur). Cinq
  /// réglages de clinique datés (registre, famille `mecef`), réglés sous le même droit que le mode ; « Tester le boîtier » rend un état NOMMÉ et le garde au
  /// journal. L'émission reste non branchée : aucune commande du boîtier n'est publiée.
  Widget _carteBoitierUsb(ContexteEcran c) {
    final mag = c.magasin;
    final fileul = ServiceInstallation.de(mag).rattache;
    final peutRegler = !fileul && c.droit.editer && gestePeutEcran(c, gesteReglageMecef);
    // Le test ne règle rien (il lit l'adresse ou la liste des ports, puis écrit au journal) : il se fait aussi sur le poste de caisse rattaché.
    final peutTester = c.droit.editer && (gestePeutEcran(c, gesteReglageMecef) || gestePeutEcran(c, gesteTesterBoitierMecef));
    final service = serviceParametres(mag, auteur: () => acteur(c).nom, horloge: () => c.aujourdhui);
    return ListenableBuilder(
        listenable: Listenable.merge([mag.collection(parCollectionParametres), mag.collection('audit')]),
        builder: (ctx, _) {
          final r = reglagesBoitierDuPoste(mag, c.aujourdhui);
          _liaison ??= ControleurFormulaire([
            ChampDef(
                nom: 'voie',
                libelle: 'Liaison USB du boîtier',
                type: TypeChamp.select,
                requis: true,
                col: ColChamp.plein,
                options: [for (final v in boitierVoies) OptionChamp(v, boitierLibellesVoies[v])]),
            const ChampDef(
                nom: 'adresse',
                libelle: 'Adresse locale du pilote',
                col: ColChamp.demi,
                indicatif: 'Adresse et port du pilote',
                aide: 'Valeur d’attente (pilote non officiel), à valider avec le pilote livré.',
                condition: (controle: 'voie', quand: [boitierVoiePiloteLocal])),
            const ChampDef(
                nom: 'chemin',
                libelle: 'Route de contrôle du pilote',
                col: ColChamp.demi,
                aide: 'À valider avec la documentation du pilote.',
                condition: (controle: 'voie', quand: [boitierVoiePiloteLocal])),
            const ChampDef(
                nom: 'port',
                libelle: 'Port série virtuel',
                col: ColChamp.demi,
                indicatif: 'COMn',
                aide: 'Le port créé par le pilote USB du constructeur, relevé à l’installation.',
                condition: (controle: 'voie', quand: [boitierVoiePortSerie])),
            ChampDef(
                nom: 'delai',
                libelle: 'Délai de réponse (secondes)',
                type: TypeChamp.nombre,
                requis: true,
                col: ColChamp.tiers,
                aide: 'Au moins $boitierDelaiMinSecondes s ; la borne haute est celle du registre des paramètres. Valeur d’attente, à valider.'),
          ], {'voie': r.voie, 'adresse': r.adresseLocale, 'chemin': r.cheminTest, 'port': r.portSerie, 'delai': '${r.delaiSecondes}'});
          final essais = essaisBoitier(mag);
          final t = _dernierTest;
          return CarteSigh(
              key: const Key('mecef:boitier-usb'),
              titre: 'Liaison USB du boîtier',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DescListeSigh([
                  ('Liaison', boitierLibellesVoies[r.voie] ?? r.voie),
                  if (r.cible.isNotEmpty) ('Cible', r.cible),
                  ('Délai de réponse', '${r.delaiSecondes} s'),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  const BadgeSigh('À valider : aucune spécification officielle du boîtier n’est publique', ton: TonSigh.attention),
                  if (r.delaiIgnore) const BadgeSigh('Délai réglé illisible : valeur d’attente appliquée', ton: TonSigh.attention),
                ]),
                const SizedBox(height: 8),
                const NoteSigh(
                    'L’émission des factures par le boîtier n’est pas branchée : son jeu de commandes n’est pas publié. Une vente encaissée reste une pro-forma, quel que soit l’état du boîtier.',
                    icone: LucideIcons.info),
                if (t != null) ...[
                  const SizedBox(height: 12),
                  NoteSigh('${t.libelle} (${t.code}) : ${t.motif} ${t.geste}',
                      key: const Key('mecef:boitier-usb:resultat'),
                      ton: t.repond ? TonSigh.succes : TonSigh.attention,
                      icone: t.repond ? LucideIcons.circleCheck : LucideIcons.plugZap),
                ],
                if (_portsDetectes != null) ...[
                  const SizedBox(height: 8),
                  Text(_portsDetectes!.isEmpty ? 'Aucun port série détecté sur ce poste.' : 'Ports détectés : ${_portsDetectes!.join(', ')}',
                      key: const Key('mecef:boitier-usb:ports'), style: const TextStyle(color: JetonsShell.slate700, fontSize: 13)),
                  if (peutRegler)
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      for (final p in _portsDetectes!)
                        BoutonSigh(
                            libelle: 'Choisir $p',
                            variante: VarianteBouton.secondaire,
                            onPressed: () {
                              _liaison!.poser('voie', boitierVoiePortSerie);
                              _liaison!.poser('port', p);
                            }),
                    ]),
                ],
                if (essais.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Journal des essais : ${essais.length} essai(s) — le dernier :',
                      style: const TextStyle(color: JetonsShell.slate700, fontSize: 12, fontWeight: FontWeight.w600)),
                  for (final e in essais.take(1))
                    Padding(
                        key: const Key('mecef:boitier-usb:dernier-essai'),
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                            '${dateFR(DateTime.parse('${e['dateHeure']}'))} ${'${e['dateHeure']}'.length >= 16 ? '${e['dateHeure']}'.substring(11, 16) : ''} — ${e['poste'] ?? ''} — ${e['utilisateur'] ?? ''} — ${(e['apres'] as Map?)?['libelle'] ?? e['reference']} (${e['reference']})',
                            style: const TextStyle(color: JetonsShell.slate700, fontSize: 13))),
                ],
                const SizedBox(height: 12),
                if (peutRegler) ...[FormulaireSigh(controleur: _liaison!), const SizedBox(height: 8)],
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (peutRegler)
                    BoutonSigh(
                        libelle: 'Enregistrer la liaison',
                        icone: LucideIcons.save,
                        onPressed: () {
                          final v = _liaison!.valider();
                          if (v == null) return;
                          final lu = num.tryParse('${v['delai']}'.trim().replaceAll(',', '.'));
                          final delai = lu != null && lu == lu.roundToDouble() ? lu.toInt() : null;
                          if (delai == null || delai < boitierDelaiMinSecondes) {
                            ToastsSigh.afficher(context, 'Délai de réponse refusé.',
                                type: TypeToast.erreur, detail: 'Un nombre entier de secondes, au moins $boitierDelaiMinSecondes.');
                            return;
                          }
                          final voie = '${v['voie']}';
                          final candidat = ReglagesBoitierUsb.depuisValeurs(
                              voie: voie, adresse: v['adresse'] ?? r.adresseLocale, chemin: v['chemin'] ?? r.cheminTest, port: v['port'] ?? r.portSerie, delai: delai);
                          final refus = candidat.reglee ? candidat.refus : null;
                          if (refus != null) {
                            ToastsSigh.afficher(context, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 9));
                            return;
                          }
                          final jour = parametreDateIso(c.aujourdhui);
                          final changements = <String, Object>{
                            if (voie != r.voie) cleBoitierVoie: voie,
                            if (candidat.adresseLocale != r.adresseLocale) cleBoitierAdresseLocale: candidat.adresseLocale,
                            if (candidat.cheminTest != r.cheminTest) cleBoitierCheminTest: candidat.cheminTest,
                            if (candidat.portSerie != r.portSerie) cleBoitierPortSerie: candidat.portSerie,
                            if (delai != r.delaiSecondes || r.delaiIgnore) cleBoitierDelaiSecondes: delai,
                          };
                          for (final e in changements.entries) {
                            final rr = service.regler(e.key, e.value, jour, motif: 'Réglé à « Configuration fiscale ».');
                            if (!rr.ok) {
                              ToastsSigh.afficher(context, '${rr.refus!.code} : ${rr.refus!.motif}',
                                  type: TypeToast.erreur, detail: rr.refus!.geste, duree: const Duration(seconds: 9));
                              return;
                            }
                          }
                          ToastsSigh.afficher(context, changements.isEmpty ? 'Liaison inchangée.' : 'Liaison du boîtier enregistrée.',
                              type: changements.isEmpty ? TypeToast.info : TypeToast.succes);
                        }),
                  if (peutTester)
                    BoutonSigh(
                        libelle: 'Tester le boîtier',
                        icone: LucideIcons.plugZap,
                        variante: VarianteBouton.secondaire,
                        onPressed: _testEnCours
                            ? null
                            : () async {
                                setState(() => _testEnCours = true);
                                final res = await essayerBoitier(mag, c.aujourdhui);
                                if (!mounted) return;
                                setState(() {
                                  _testEnCours = false;
                                  _dernierTest = res;
                                });
                              }),
                  if (peutTester)
                    BoutonSigh(
                        libelle: 'Détecter les ports',
                        icone: LucideIcons.usb,
                        variante: VarianteBouton.secondaire,
                        onPressed: () async {
                          List<String> ports;
                          try {
                            ports = await sondeBoitierDuPoste().listerPorts();
                          } catch (_) {
                            ports = const [];
                          }
                          if (!mounted) return;
                          setState(() => _portsDetectes = ports);
                        }),
                ]),
                if (!peutRegler && !fileul)
                  const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: NoteSigh('La liaison se règle par les rôles qui détiennent le droit « configuration MECeF ».', icone: LucideIcons.lock)),
                if (fileul)
                  const Padding(padding: EdgeInsets.only(top: 8), child: NoteSigh(ApplicateurConfiguration.motifGarde, icone: LucideIcons.lock)),
              ]));
        });
  }

  /// CE QUI EST PRÊT ET CE QUI MANQUE, mode par mode (écran des modes MECeF, Direction de Baguidi, 16/11/2026, E3760) : le mode retenu est marqué, et aucun des
  /// deux n'est configuré tant que son adaptateur n'est pas livré (lot M3) — aucun numéro n'est simulé.
  Widget _etatsDesModes(String actuel, String? modele) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in mecefEtatsDesModes(modeleBoitier: modele))
          Container(
              key: Key('mecef:etat-mode:${e.mode}'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  border: Border.all(color: e.mode == actuel ? JetonsShell.navy800 : JetonsShell.slate200),
                  borderRadius: BorderRadius.circular(8)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(e.libelle, style: const TextStyle(color: JetonsShell.navy900, fontSize: 14, fontWeight: FontWeight.w600)),
                  if (e.mode == actuel) const BadgeSigh('Mode retenu', ton: TonSigh.navy),
                  BadgeSigh(e.configure ? 'Configuré' : 'Non configuré', ton: e.configure ? TonSigh.succes : TonSigh.attention),
                ]),
                const SizedBox(height: 8),
                const Text('Prêt au poste', style: TextStyle(color: JetonsShell.slate700, fontSize: 12, fontWeight: FontWeight.w600)),
                for (final l in e.pret) _puce(l, LucideIcons.circleCheck, JetonsShell.success600),
                const SizedBox(height: 4),
                const Text('Ce qui manque', style: TextStyle(color: JetonsShell.slate700, fontSize: 12, fontWeight: FontWeight.w600)),
                for (final l in e.manque) _puce(l, LucideIcons.plugZap, JetonsShell.warning600),
              ])),
      ]);

  Widget _puce(String texte, IconData icone, Color couleur) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icone, size: 14, color: couleur),
          const SizedBox(width: 6),
          Expanded(child: Text(texte, style: const TextStyle(color: JetonsShell.slate700, fontSize: 13))),
        ]),
      );

  /// LE RÉFÉRENTIEL e-MCF (Direction, 24/11/2026, « rien ne doit rester en dur ») : types de facture, groupes de taxe et d'AIB, modes de paiement lus de la collection `referentielsEmcf`
  /// (versions datées, graine livrée en données, écrite par la mère et diffusée), jamais de constantes du code. MODIFIABLE (décision de l'utilisateur, 10/12/2026) : « Modifier le
  /// référentiel » ajoute, modifie, archive une entrée de chaque liste et enregistre une nouvelle version datée (droits de l'écran MECeF : droit d'écrire et geste `reglage_mecef`, poste
  /// mère ; un fileul le lit). La mise à jour depuis l'API (`taxGroups`, `invoiceTypes`,
  /// `paymentTypes`) est une fonction du contrat (`AdaptateurMecefEmcfRest.lireReferentiel`), non branchée tant que le jeton de la DGI n'est pas fourni ; aucune commande ne la propose d'ici là.
  Widget _carteReferentielEmcf(ContexteEcran c) {
    final col = c.magasin.collection(mecefCollectionReferentiel);
    return ListenableBuilder(
        listenable: col,
        builder: (ctx, _) {
          final jour = parametreDateIso(c.aujourdhui);
          final r = ReferentielEmcf.enVigueur(col.actives, jour);
          final versions = [for (final f in col.actives) ReferentielEmcf.depuisFiche(f)].whereType<ReferentielEmcf>().toList()..sort((a, b) => b.dateEffet.compareTo(a.dateEffet));
          String liste(List<EntreeEmcf> l) => l.map((e) => e.libelle.isEmpty ? e.code : '${e.code} (${e.libelle})').join(' · ');
          final peut = !ServiceInstallation.de(c.magasin).rattache && c.droit.editer && gestePeutEcran(c, gesteReglageMecef);
          return CarteSigh(
              key: const Key('mecef:referentiel-emcf'),
              titre: 'Référentiel e-MCF',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (r == null)
                  const NoteSigh('Aucune version du référentiel e-MCF n’est en vigueur : les demandes e-MCF sont refusées tant qu’il n’est pas importé.',
                      key: Key('mecef:referentiel-absent'), ton: TonSigh.attention, icone: LucideIcons.triangleAlert)
                else ...[
                  DescListeSigh([
                    ('En vigueur depuis', dateFR(DateTime.parse(r.dateEffet))),
                    ('Types de facture', liste(r.typesFacture)),
                    ('Groupes de taxe', liste(r.groupesTaxe)),
                    ('Groupes d’AIB', liste(r.groupesAib)),
                    ('Modes de paiement', liste(r.modesPaiement)),
                    ('Source', r.source),
                  ]),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    if (r.aValider) const BadgeSigh('À valider', ton: TonSigh.attention),
                    BadgeSigh('${versions.length} version(s) datée(s)', ton: TonSigh.neutre),
                  ]),
                ],
                const SizedBox(height: 8),
                const NoteSigh(
                    'Ce référentiel est une donnée de la clinique, versionnée par date et diffusée par la mère. Il se modifie ici ; sa mise à jour depuis l’e-MCF sera proposée dès que le jeton sera fourni.',
                    icone: LucideIcons.info),
                if (peut) ...[
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: BoutonSigh(
                          key: const Key('mecef:referentiel-modifier'),
                          libelle: 'Modifier le référentiel',
                          icone: LucideIcons.pencil,
                          variante: VarianteBouton.secondaire,
                          onPressed: () => modifierReferentielEmcf(ctx, c, r))),
                ],
              ]));
        });
  }

  /// LE COMPTE e-MECeF (02/12/2026) : IFU (13 chiffres), adresse de l'API et groupe de taxe (réglages de clinique, sans défaut) et JETON (le JWT du compte e-MECeF). Le jeton est saisi, CHIFFRÉ
  /// par le poste, MASQUÉ ici et jamais relu : le champ reste vide après l'enregistrement, seul « défini » s'affiche. « Tester la configuration » joint l'API (GET /api/info/status).
  ///
  /// UN SEUL JETON POUR LA CLINIQUE (correction de l'utilisateur, 10/12/2026) : le JETON (commun à tous les postes, un seul e-MCF) se SAISIT UNE FOIS, À LA MÈRE ; il est rangé dans
  /// la configuration `secretsEmecef` sans journal et diffusé chiffré aux postes desktop, jamais vers un téléphone. Sur un FILEUL, aucun champ de saisie : l'IFU, le groupe de taxe et
  /// l'adresse (communs) s'affichent en lecture, et le jeton se dit seulement « reçu de la mère : oui / non ». Chaque poste de caisse transmet lui-même avec ce jeton.
  Widget _carteEmecef(ContexteEcran c) {
    final mag = c.magasin;
    final fileul = ServiceInstallation.de(mag).rattache;
    final peut = !fileul && c.droit.editer && gestePeutEcran(c, gesteReglageMecef);
    final service = serviceParametres(mag, auteur: () => acteur(c).nom, horloge: () => c.aujourdhui);
    return ListenableBuilder(
        listenable: Listenable.merge([mag.collection(parCollectionParametres), mag.collection(mecefColSecrets)]),
        builder: (ctx, _) {
          final config = configEmecefDuPoste(mag, c.aujourdhui);
          final dos = EtatEmecefPoste.dossier;
          final brut = dos == null ? const <String, Object?>{} : ConfigEmecefPoste.lireBrut(dos);
          final defini = jetonCliniqueRecu(mag);
          _emecef ??= ControleurFormulaire([
            const ChampDef(nom: 'ifu', libelle: 'IFU de la clinique (13 chiffres)', indicatif: 'à renseigner', col: ColChamp.demi),
            const ChampDef(nom: 'groupe', libelle: 'Groupe de taxe des lignes', indicatif: 'A par défaut', col: ColChamp.demi, aide: 'Graine : A (décision du 10/12/2026).'),
            const ChampDef(nom: 'adresse', libelle: 'Adresse de l’API e-MECeF (https)', indicatif: 'à renseigner', col: ColChamp.plein),
            const ChampDef(
                nom: 'jeton',
                libelle: 'Jeton du compte e-MECeF de la clinique',
                type: TypeChamp.motDePasse,
                col: ColChamp.plein,
                aide: 'Un seul jeton pour toute la clinique, saisi ici une fois : diffusé chiffré aux postes de caisse, jamais affiché, jamais relu, jamais journalisé, jamais vers un téléphone. Laisser vide pour le conserver.'),
          ], {'ifu': config.ifu, 'groupe': config.groupeTaxe, 'adresse': config.adresseApi, 'jeton': ''});
          void erreur(RefusMecef r) => ToastsSigh.afficher(context, '${r.code} : ${r.motif}', type: TypeToast.erreur, detail: r.geste, duree: const Duration(seconds: 9));
          String ou(String v) => v.trim().isEmpty ? 'à régler à la mère' : v.trim();
          return CarteSigh(
              titre: 'Compte e-MECeF',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (fileul) ...[
                  DescListeSigh([
                    ('IFU de la clinique', ou(config.ifu)),
                    ('Groupe de taxe des lignes', ou(config.groupeTaxe)),
                    ('Adresse de l’API en service', ou(config.adresseApi)),
                    ('Jeton reçu de la mère', defini ? 'oui' : 'non'),
                  ]),
                  const SizedBox(height: 8),
                  const NoteSigh(ApplicateurConfiguration.motifGarde, icone: LucideIcons.lock),
                ] else ...[
                  FormulaireSigh(controleur: _emecef!),
                  const SizedBox(height: 8),
                  Text(key: const Key('mecef:emecef:jeton-etat'), 'Jeton de la clinique : ${masqueJeton(defini ? '*' : '')}',
                      style: const TextStyle(color: JetonsShell.slate700, fontSize: 13)),
                ],
                if (brut['testeLe'] != null)
                  Text(key: const Key('mecef:emecef:test'), 'Dernier test : ${brut['testeOk'] == true ? 'compte joint' : 'échec — ${brut['testeEchec'] ?? ''}'}',
                      style: TextStyle(color: brut['testeOk'] == true ? JetonsShell.success700 : JetonsShell.danger700, fontSize: 13)),
                if (config.seulJetonManquant) ...[
                  const SizedBox(height: 8),
                  NoteSigh(key: const Key('mecef:emecef:jeton-absent'), '${config.refus!.motif} ${config.refus!.geste}', ton: TonSigh.attention, icone: LucideIcons.keyRound),
                ] else if (!config.complete) ...[
                  const SizedBox(height: 8),
                  NoteSigh('Ce qui manque : ${config.manques.join(' ; ')}. Tant que la configuration est incomplète, une vente reste une pro-forma.', ton: TonSigh.attention, icone: LucideIcons.plugZap),
                ],
                const SizedBox(height: 12),
                if (fileul)
                  const SizedBox.shrink()
                else if (!peut)
                  const NoteSigh('Le compte e-MECeF se règle par les rôles qui détiennent le droit « configuration MECeF ».', icone: LucideIcons.lock)
                else
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    BoutonSigh(
                        key: const Key('mecef:emecef:enregistrer'),
                        libelle: 'Enregistrer le compte',
                        icone: LucideIcons.save,
                        onPressed: () {
                          final v = _emecef!.valider();
                          if (v == null) return;
                          final ifu = '${v['ifu'] ?? ''}'.trim();
                          final adresse = '${v['adresse'] ?? ''}'.trim();
                          if (ifu.isNotEmpty && !mecefIfuValide(ifu)) return erreur(const RefusMecef(mecefCodeIfuInvalide, 'L’IFU doit compter exactement 13 chiffres.', 'Corriger l’IFU.'));
                          if (adresse.isNotEmpty && !mecefAdresseApiValide(adresse)) return erreur(const RefusMecef(mecefCodeAdresseInvalide, 'L’adresse de l’API doit être une adresse https, sans identifiant ni paramètre.', 'Corriger l’adresse.'));
                          final jeton = '${v['jeton'] ?? ''}'.trim();
                          if (jeton.isNotEmpty) {
                            final r = ecrireJetonClinique(mag, jeton, maintenant: c.aujourdhui);
                            if (r != null) return erreur(r);
                          }
                          // Un champ d'adresse laissé VIDE n'efface pas l'adresse en service (posée par « Activer l'essai » ou « Activer la production », 10/12/2026).
                          final reglages = {
                            mecefCleEmecefIfu: ifu,
                            if (adresse.isNotEmpty) mecefCleEmecefAdresseApi: adresse,
                            mecefCleEmecefGroupeTaxe: '${v['groupe'] ?? ''}'.trim()
                          };
                          final actuels = {mecefCleEmecefIfu: config.ifu, mecefCleEmecefAdresseApi: config.adresseApi, mecefCleEmecefGroupeTaxe: config.groupeTaxe};
                          for (final e in reglages.entries) {
                            if (e.value == actuels[e.key]) continue;
                            final r = service.regler(e.key, e.value, parametreDateIso(c.aujourdhui), motif: 'Réglé à « Configuration fiscale ».');
                            if (!r.ok) return erreur(RefusMecef(r.refus!.code, r.refus!.motif, r.refus!.geste));
                          }
                          // Le champ du jeton est vidé : il n'est jamais relu.
                          _emecef!.poser('jeton', '');
                          ToastsSigh.afficher(context, jeton.isEmpty ? 'Compte e-MECeF enregistré.' : 'Compte e-MECeF enregistré ; jeton de la clinique rangé et diffusé aux postes (jamais affiché).',
                              type: TypeToast.succes);
                          setState(() {});
                        }),
                    BoutonSigh(
                        key: const Key('mecef:emecef:tester'),
                        libelle: 'Tester la configuration',
                        icone: LucideIcons.plugZap,
                        variante: VarianteBouton.secondaire,
                        onPressed: () async {
                          final r = await testerEmecefDuPoste(mag, c.aujourdhui);
                          // Ce que le compte a rendu (NIM, expiration du jeton) : gardé en mémoire pour « Boîtier de ce poste », jamais écrit.
                          dernierStatutEmecef.value = r.statut;
                          if (!mounted) return;
                          if (r.ok) {
                            ToastsSigh.afficher(context, 'Compte e-MECeF joint.', type: TypeToast.succes, detail: 'NIM ${r.statut!.nim ?? '—'} — ${r.statut!.actif ? 'actif' : 'inactif'}${r.statut!.jetonValideJusqu == null ? '' : ' — jeton valide jusqu’au ${r.statut!.jetonValideJusqu}'}.');
                          } else {
                            erreur(r.refus!);
                          }
                          setState(() {});
                        }),
                    if (defini)
                      BoutonSigh(
                          key: const Key('mecef:emecef:effacer-jeton'),
                          libelle: 'Retirer le jeton',
                          icone: LucideIcons.trash2,
                          variante: VarianteBouton.secondaire,
                          onPressed: () {
                            ecrireJetonClinique(mag, '', maintenant: c.aujourdhui);
                            if (dos != null) ConfigEmecefPoste.effacerJeton(dos);
                            ToastsSigh.afficher(context, 'Jeton de la clinique retiré (sur tous les postes à la prochaine synchronisation).', type: TypeToast.info);
                            setState(() {});
                          }),
                  ]),
              ]));
        });
  }

  /// L'IMPRIMANTE DE CAISSE (Direction de Baguidi, 16/11/2026, E3761) : trois réglages de clinique, réglés sous le même droit que le mode. Aucun modèle n'est
  /// fourni pour Baguidi : modèle et interface « à renseigner », marqués à valider. Seule la largeur sert : l'aperçu et le PDF du ticket la prennent. Aucun
  /// pilote d'impression n'est branché.
  Widget _carteImprimante(ContexteEcran c) {
    final mag = c.magasin;
    final fileul = ServiceInstallation.de(mag).rattache;
    // AX (23/11/2026) : l'imprimante de caisse a son DROIT PROPRE, distinct de la configuration MECeF.
    final peut = !fileul && c.droit.editer && gestePeutEcran(c, gesteReglageImprimanteCaisse);
    final service = serviceParametres(mag, auteur: () => acteur(c).nom, horloge: () => c.aujourdhui);
    return ListenableBuilder(
        listenable: mag.collection(parCollectionParametres),
        builder: (ctx, _) {
          // L'imprimante de la CLINIQUE (celle que règle cet écran) ; la valeur propre d'un fileul (« Paramètres de ce poste ») est dite à part, jamais recopiée dans le formulaire.
          final imp = imprimanteCaisseDeLaClinique(mag, c.aujourdhui);
          final duPoste = imprimanteCaisseDuPoste(mag, c.aujourdhui);
          // Les valeurs PROPRES de l'imprimante (celles qui comptent quand elle n'est pas le boîtier), lues telles que réglées : le formulaire ne recopie pas le
          // modèle du boîtier dans le champ de l'imprimante.
          final jourLu = parametreDateIso(c.aujourdhui);
          String propre(String cle) => '${service.valeur(cle, jourLu) ?? ''}'.trim();
          if (_imprimantesDetectees == null && !_detectionImprimantes) {
            _detectionImprimantes = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => _detecterImprimantes());
          }
          final detectees = _imprimantesDetectees ?? const <ImprimanteSysteme>[];
          final modeleActuel = propre(cleImprimanteModele);
          final optionsImprimante = <OptionChamp>[
            const OptionChamp('', 'Aucune imprimante choisie'),
            for (final i in detectees) OptionChamp(i.nom, i.libelle),
            if (modeleActuel.isNotEmpty && !detectees.any((i) => i.nom == modeleActuel)) OptionChamp(modeleActuel, '$modeleActuel — non détectée sur ce poste'),
          ];
          _imprimante ??= ControleurFormulaire([
            const ChampDef(
                nom: 'imprimanteIntegree',
                libelle: 'L’imprimante de caisse est le boîtier MECeF (une machine, deux fonctions)',
                type: TypeChamp.case_,
                col: ColChamp.plein,
                aide: 'Coché : le modèle et l’interface sont ceux du boîtier, les deux champs ci-dessous ne servent pas. Décoché : une imprimante distincte, à décrire ci-dessous.'),
            ChampDef(
                nom: 'imprimanteModele',
                // Libellé court et sans texte d'aide sous la liste (décision de l'utilisateur du 10/12/2026) ; le comportement ne change pas.
                libelle: 'Imprimante de tickets',
                type: TypeChamp.select,
                col: ColChamp.tiers,
                options: optionsImprimante),
            const ChampDef(
                nom: 'imprimanteLargeur',
                libelle: 'Largeur du papier (mm)',
                type: TypeChamp.nombre,
                requis: true,
                col: ColChamp.tiers,
                aide: 'De $imprimanteLargeurMinMm à $imprimanteLargeurMaxMm mm.'),
            const ChampDef(nom: 'imprimanteInterface', libelle: 'Interface', col: ColChamp.tiers, indicatif: 'USB, série, réseau… (à renseigner)'),
          ], {'imprimanteIntegree': imp.integree, 'imprimanteModele': propre(cleImprimanteModele), 'imprimanteLargeur': '${imp.largeurMm}', 'imprimanteInterface': propre(cleImprimanteInterface)});
          return CarteSigh(
              key: const Key('mecef:imprimante'),
              titre: 'Imprimante de caisse',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                      child: DescListeSigh([
                    ('Modèle', imp.modeleAffiche),
                    ('Largeur du papier', '${imp.largeurMm} mm'),
                    ('Interface', imp.interfaceAffichee),
                  ])),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  if (imp.aRenseigner) const BadgeSigh('Choisir l’imprimante dans la liste détectée', ton: TonSigh.attention),
                ]),
                const SizedBox(height: 8),
                if (duPoste.resume != imp.resume) ...[
                  NoteSigh('Ce poste imprime avec ses valeurs propres (« Paramètres de ce poste ») : ${duPoste.resume}.',
                      key: const Key('mecef:imprimante-propre'), icone: LucideIcons.monitor),
                  const SizedBox(height: 8),
                ],
                if (imp.largeurIgnoree)
                  NoteSigh('La largeur réglée (${imp.largeurReglee}) n’est pas lisible (de $imprimanteLargeurMinMm à $imprimanteLargeurMaxMm mm) : le ticket garde $imprimanteLargeurDefautMm mm.',
                      ton: TonSigh.attention, icone: LucideIcons.triangleAlert),
                const SizedBox(height: 12),
                if (fileul)
                  const NoteSigh(ApplicateurConfiguration.motifGarde, icone: LucideIcons.lock)
                else if (!peut)
                  const NoteSigh('L’imprimante se règle par les rôles qui détiennent le droit « Régler l’imprimante de caisse » (d’origine : l’administrateur et la Directrice Administrative).', icone: LucideIcons.lock)
                else ...[
                  FormulaireSigh(controleur: _imprimante!),
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: BoutonSigh(
                          key: const Key('mecef:imprimante-detecter'),
                          libelle: _detectionImprimantes ? 'Détection en cours…' : 'Détecter les imprimantes',
                          icone: LucideIcons.refreshCw,
                          onPressed: _detectionImprimantes ? null : _detecterImprimantes)),
                  if (_imprimantesDetectees != null && _imprimantesDetectees!.isEmpty) ...[
                    const SizedBox(height: 8),
                    const NoteSigh('Aucune imprimante détectée sur ce poste. Brancher l’imprimante, vérifier qu’elle est installée dans Windows, puis « Détecter les imprimantes ».',
                        key: Key('mecef:imprimante-aucune'), icone: LucideIcons.triangleAlert, ton: TonSigh.attention),
                  ],
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: BoutonSigh(
                          libelle: 'Enregistrer l’imprimante',
                          icone: LucideIcons.save,
                          onPressed: () {
                            final v = _imprimante!.valider();
                            if (v == null) return;
                            final lue = num.tryParse('${v['imprimanteLargeur']}'.trim().replaceAll(',', '.'));
                            final largeur = lue != null && lue == lue.roundToDouble() ? lue.toInt() : null;
                            if (largeur == null || largeur < imprimanteLargeurMinMm || largeur > imprimanteLargeurMaxMm) {
                              ToastsSigh.afficher(context, 'Largeur du papier refusée.',
                                  type: TypeToast.erreur, detail: 'Un nombre entier de millimètres, de $imprimanteLargeurMinMm à $imprimanteLargeurMaxMm.');
                              return;
                            }
                            final jour = parametreDateIso(c.aujourdhui);
                            final integree = v['imprimanteIntegree'] == true;
                            final modeleChoisi = '${v['imprimanteModele'] ?? ''}'.trim();
                            final choisie = detectees.where((i) => i.nom == modeleChoisi).firstOrNull;
                            final interfaceSaisie = '${v['imprimanteInterface'] ?? ''}'.trim();
                            // L'interface se déduit du port de l'imprimante choisie quand elle n'est pas saisie.
                            final interfaceFinale = interfaceSaisie.isEmpty && choisie != null && choisie.interface.isNotEmpty ? choisie.interface : interfaceSaisie;
                            final changements = <String, Object>{
                              if (integree != imp.integree) cleImprimanteIntegree: integree,
                              if (modeleChoisi != propre(cleImprimanteModele)) cleImprimanteModele: modeleChoisi,
                              if (largeur != imp.largeurMm || imp.largeurIgnoree) cleImprimanteLargeurPapier: largeur,
                              if (interfaceFinale != propre(cleImprimanteInterface)) cleImprimanteInterface: interfaceFinale,
                            };
                            for (final e in changements.entries) {
                              final r = service.regler(e.key, e.value, jour, motif: 'Réglé à « Configuration fiscale ».');
                              if (!r.ok) {
                                ToastsSigh.afficher(context, '${r.refus!.code} : ${r.refus!.motif}',
                                    type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 9));
                                return;
                              }
                            }
                            ToastsSigh.afficher(context, changements.isEmpty ? 'Imprimante inchangée.' : 'Imprimante de caisse enregistrée.',
                                type: changements.isEmpty ? TypeToast.info : TypeToast.succes);
                          })),
                ],
              ]));
        });
  }

  /// LE MODE DE CERTIFICATION (lot L3, décision de la Direction du 09/11/2026) : boîtier physique (défaut) ou e-MECeF, paramètre `mecef.mode` du registre du
  /// lot L0 (en base, versionné par date, synchronisé par le journal). Réglé par l'administrateur ou la Directrice Administrative, sur la mère ; un fileul le
  /// reçoit. Aucun adaptateur n'est branché : le mode e-MECeF est « non configuré, dossier d'interface DGI requis » et le boîtier attend son adaptateur (lot M3).
  Widget _carteMode(ContexteEcran c) {
    final mag = c.magasin;
    final fileul = ServiceInstallation.de(mag).rattache;
    // Q5 (17/11/2026) : la configuration MECeF est un DROIT PAR RÉGLAGE de la fiche de rôle (origine : l'administrateur et la Directrice Administrative), jamais une liste de rôles écrite ici.
    final peut = !fileul && c.droit.editer && gestePeutEcran(c, gesteReglageMecef);
    final service = serviceParametres(mag, auteur: () => acteur(c).nom, horloge: () => c.aujourdhui);
    return ListenableBuilder(
        listenable: mag.collection(parCollectionParametres),
        builder: (ctx, _) {
          final actuel = modeMecefDuPoste(mag, c.aujourdhui);
          // Le MODÈLE du boîtier (Direction de Baguidi, 16/11/2026 : un ELTRADE CC300) : réglage de clinique `mecef.modeleBoitier`, réglé sous le même droit.
          final modele = modeleBoitierDuPoste(mag, c.aujourdhui);
          _mode ??= ControleurFormulaire([
            ChampDef(
                nom: 'mode',
                libelle: 'Mode de certification des factures',
                type: TypeChamp.select,
                requis: true,
                // Mode et modèle du boîtier sur UNE rangée (Direction, 01/12/2026).
                col: ColChamp.demi,
                options: [for (final k in mecefModes) OptionChamp(k, mecefLibellesModes[k])]),
            const ChampDef(
                nom: 'modele',
                libelle: 'Modèle du boîtier MECeF',
                col: ColChamp.demi,
                aide: 'Nomme l’appareil (écran, pièce, journal MECeF). Ne branche aucun protocole : l’intégration est à fournir par l’éditeur du boîtier.'),
          ], {'mode': actuel, 'modele': modele ?? ''});
          return CarteSigh(
              titre: 'Mode de certification',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                FormulaireSigh(controleur: _mode!),
                const SizedBox(height: 12),
                if (actuel == 'emecef' && !configEmecefDuPoste(mag, c.aujourdhui).complete)
                  const NoteSigh(
                      'e-MECeF : non configuré, dossier d’interface DGI requis. Aucun document remis ne décrit le protocole (adresse, authentification, format des messages) : rien n’est supposé. Une vente est encaissée, reste une pro-forma et ne reçoit aucun numéro ; elle se retransmet quand l’interface sera branchée.',
                      ton: TonSigh.attention,
                      icone: LucideIcons.plugZap),
                const SizedBox(height: 12),
                _etatsDesModes(actuel, modele),
                const SizedBox(height: 8),
                Row(key: const Key('mecef-adaptateur-boitier'), children: [
                  const Icon(LucideIcons.plugZap, size: 16, color: JetonsShell.warning600),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text('${mecefMentionAdaptateurBoitier(modele)[0].toUpperCase()}${mecefMentionAdaptateurBoitier(modele).substring(1)} (adaptateur non configuré).',
                          style: const TextStyle(color: JetonsShell.slate700, fontSize: 14))),
                ]),
                const SizedBox(height: 12),
                if (fileul)
                  const NoteSigh(ApplicateurConfiguration.motifGarde, icone: LucideIcons.lock)
                else if (!peut)
                  const NoteSigh('Le mode se règle par les rôles qui détiennent le droit « configuration MECeF » (d’origine : l’administrateur et la Directrice Administrative).', icone: LucideIcons.lock)
                else
                  Align(
                      alignment: Alignment.centerLeft,
                      child: BoutonSigh(
                          libelle: 'Enregistrer le mode',
                          icone: LucideIcons.save,
                          onPressed: () {
                            final v = _mode!.valider();
                            if (v == null) return;
                            final r = v['mode'] == actuel
                                ? null
                                : service.regler(mecefCleMode, v['mode'], parametreDateIso(c.aujourdhui), motif: 'Réglé à « Configuration fiscale ».');
                            if (r != null && !r.ok) {
                              ToastsSigh.afficher(context, '${r.refus!.code} : ${r.refus!.motif}',
                                  type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 9));
                              return;
                            }
                            final nouveauModele = '${v['modele'] ?? ''}'.trim();
                            if (nouveauModele != (modele ?? '')) {
                              final rm = service.regler(mecefCleModeleBoitier, nouveauModele, parametreDateIso(c.aujourdhui), motif: 'Réglé à « Configuration fiscale ».');
                              if (!rm.ok) {
                                ToastsSigh.afficher(context, '${rm.refus!.code} : ${rm.refus!.motif}',
                                    type: TypeToast.erreur, detail: rm.refus!.geste, duree: const Duration(seconds: 9));
                                return;
                              }
                            }
                            ToastsSigh.afficher(context,
                                'Mode enregistré : ${mecefLibellesModes[v['mode']] ?? v['mode']}${nouveauModele.isEmpty ? '' : ' — boîtier $nouveauModele'}.',
                                type: TypeToast.succes);
                          })),
              ]));
        });
  }

  /// Un contrôle et son état RÉEL : coché seulement s'il est satisfait (jamais coché d'office).
  Widget _controle(String libelle, bool ok) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Icon(ok ? LucideIcons.circleCheck : LucideIcons.triangleAlert, size: 16, color: ok ? JetonsShell.success600 : JetonsShell.warning600),
          const SizedBox(width: 8),
          Expanded(
              child: Text(libelle,
                  style: const TextStyle(color: JetonsShell.slate700, fontSize: 14))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mag = c.magasin;
    final p = paramFiscal(mag);
    // LA FACTURE D'UN PATIENT NE PORTE PAS D'AIB (Direction de Baguidi, 16/11/2026, E3773) : l'écran ne lit plus de taux au barème pour la vente ; il dit que
    // l'AIB est sans objet sur la facture d'un patient et où l'acheteur et l'AIB gardent un sens. Le barème se règle toujours aux Paramètres (achats).
    const aibTexte = 'sans objet sur la facture d’un patient (le patient paie le total)';
    if (!_pret) {
      _pret = true;
      _f = ControleurFormulaire([
        const ChampDef.section('Identification légale de l’émetteur'),
        const ChampDef(lectureSeule: true, 
            nom: 'raisonSociale',
            libelle: 'Raison sociale',
            requis: true,
            col: ColChamp.plein),
        const ChampDef(lectureSeule: true, nom: 'ifu', libelle: 'IFU', requis: true),
        const ChampDef(lectureSeule: true, nom: 'rccm', libelle: 'RCCM', requis: true),
        const ChampDef(lectureSeule: true, 
            nom: 'autorisation',
            libelle: 'N° d’autorisation d’ouverture',
            col: ColChamp.plein),
        const ChampDef(lectureSeule: true, nom: 'adresse', libelle: 'Adresse', col: ColChamp.plein),
        const ChampDef(lectureSeule: true, nom: 'telephone', libelle: 'Téléphones'),
        const ChampDef(lectureSeule: true, nom: 'email', libelle: 'Adresse électronique'),
        const ChampDef.section('Paramètres d’émission'),
        const ChampDef(lectureSeule: true, 
            nom: 'prefixeFacture',
            libelle: 'Préfixe des factures',
            aide: 'La numérotation doit rester strictement séquentielle. Elle se règle à « Fiscalité & identité légale › Numérotation des pièces ».'),
        const ChampDef(lectureSeule: true, nom: 'prefixeAvoir', libelle: 'Préfixe des avoirs'),
        const ChampDef(lectureSeule: true, nom: 'prefixeProforma', libelle: 'Préfixe des pro-forma'),
        const ChampDef(lectureSeule: true, 
            nom: 'prochainNumero',
            libelle: 'Prochain numéro',
            type: TypeChamp.nombre),
        ChampDef(lectureSeule: true, 
            nom: 'regimeTva',
            libelle: 'Régime de TVA',
            type: TypeChamp.select,
            requis: true,
            options: [for (final r in p.regimes) OptionChamp(r.id, r.libelle)]),
        const ChampDef(lectureSeule: true, nom: 'devise', libelle: 'Devise'),
      ], {
        'raisonSociale': IdentiteClinique.nom,
        'ifu': IdentiteClinique.ifu,
        'rccm': IdentiteClinique.rccm,
        'autorisation': IdentiteClinique.autorisationOuverture,
        'adresse': IdentiteClinique.bp,
        'telephone': IdentiteClinique.telephones.join(' / '),
        'email': IdentiteClinique.email,
        // Lus au référentiel de numérotation (« Fiscalité & identité légale › Numérotation des pièces ») : la version en vigueur AUJOURD'HUI, l'année du jour.
        'prefixeFacture': racineNumero('caisse.factures', date: c.aujourdhui),
        'prefixeAvoir': racineNumero('caisse.avoirs', date: c.aujourdhui),
        'prefixeProforma': racineNumero('caisse.proformas', date: c.aujourdhui),
        // Le prochain numéro de la SÉRIE, archivées comprises : « actives + 1 » repartirait de 1 après l'archivage du jeu de démonstration (RG-01, D6).
        'prochainNumero': '${rangMaximal('caisse.factures', date: c.aujourdhui, existants: mag.collection('factures').toutes) + 1}',
        'regimeTva': p.regimeTva,
        'devise': IdentiteClinique.devise,
      });
    }
    if (widget.restreint) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const CarteBoitierPoste(),
        const SizedBox(height: 16),
        _carteMode(c),
        const SizedBox(height: 16),
        _carteEmecef(c),
        const SizedBox(height: 16),
        _carteBoitierUsb(c),
        const SizedBox(height: 16),
        _carteImprimante(c),
      ]);
    }
    return LayoutBuilder(builder: (context, k) {
      final carteConfig = CarteSigh(
        titre: 'Paramètres fiscaux',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormulaireSigh(controleur: _f!),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            // La configuration fiscale commande TOUTES les factures normalisées à venir : elle ne se règle pas depuis un profil qui ne fait que consulter.
            // Ces valeurs ne se saisissent pas ici : l'identité fiscale se règle à « Paramètres fiscaux (IFU / RCCM) » (Direction, 26/11/2026 : plus de saisie « journalisée, non appliquée »).
            BoutonSigh(
                libelle: 'Modifier les paramètres fiscaux',
                icone: LucideIcons.squarePen,
                onPressed: () => c.aller('cfg-fiscalite')),
            BoutonSigh(
                libelle: 'Tester la connexion au dispositif',
                icone: LucideIcons.plugZap,
                variante: VarianteBouton.secondaire,
                // Lot L3 : le test n'annonce plus une connexion qu'aucun appareil n'a établie (ni délai de réponse inventé) ; sans adaptateur il refuse en nommant.
                onPressed: () {
                  final refus = adaptateurDuPoste(mag, c.aujourdhui).refus;
                  if (refus != null) {
                    ToastsSigh.afficher(context, '${refus.code} : ${refus.motif}',
                        type: TypeToast.attention, detail: refus.geste, duree: const Duration(seconds: 9));
                  }
                }),
          ]),
        ]),
      );
      final gauche = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _carteMode(c),
        const SizedBox(height: 16),
        _carteBoitierUsb(c),
        const SizedBox(height: 16),
        _carteImprimante(c),
        const SizedBox(height: 16),
        _carteReferentielEmcf(c),
        const SizedBox(height: 16),
        carteConfig,
      ]);
      // Les contrôles à l'émission dans leur état RÉEL : aucun n'est coché d'office.
      final controles = <(String, bool)>[
        ('IFU émetteur renseigné', IdentiteClinique.ifu.trim().isNotEmpty),
        ('RCCM renseigné', IdentiteClinique.rccm.trim().isNotEmpty),
        ('Référentiel e-MCF en vigueur', ReferentielEmcf.enVigueur(mag.collection(mecefCollectionReferentiel).actives, parametreDateIso(c.aujourdhui)) != null),
        ('Groupe de taxe des lignes réglé', groupesTaxeDuPoste(mag, c.aujourdhui).global.trim().isNotEmpty),
        ('Dispositif de certification configuré', refusRelance(mag, c.aujourdhui) == null),
      ];
      final droite = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CarteSigh(
                titre: 'Mentions portées sur chaque facture',
                child: DescListeSigh([
                  ('Dénomination', IdentiteClinique.nom),
                  ('Adresse', IdentiteClinique.bp),
                  ('Téléphones', IdentiteClinique.telephones.join(' / ')),
                  ('Adresse électronique', IdentiteClinique.email),
                  ('IFU', IdentiteClinique.ifu),
                  ('RCCM', IdentiteClinique.rccm),
                  ('Autorisation d’ouverture', IdentiteClinique.autorisationOuverture),
                  ('Devise', IdentiteClinique.devise),
                  ('Régime de TVA', p.regime.libelle),
                  ('Taux de TVA appliqué', '${p.tauxTva} %'),
                  // Le libellé de la maquette (« Taux d’AIB (%) ») est conservé, en lecture : sans objet sur la facture d'un patient (E3773).
                  ('Taux d’AIB (%)', aibTexte),
                ])),
            const SizedBox(height: 16),
            CarteSigh(
                key: const Key('mecef:controles'),
                titre: 'Contrôles à l’émission (état réel)',
                child: Column(children: [
                  for (final (libelle, ok) in controles) _controle(libelle, ok),
                ])),
          ]);
      final dispositif = k.maxWidth < 1024
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              gauche,
              const SizedBox(height: 16),
              droite,
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: gauche),
              const SizedBox(width: 16),
              Expanded(child: droite),
            ]);
      // Les onglets de la configuration fiscale (Direction, 06/12/2026) : le dispositif (mode, boîtier, imprimante, référentiel, paramètres), l'identité et l'en-tête, l'API,
      // les groupes de taxe et l'aperçu du ticket.
      return OngletsSigh(onglets: [
        OngletDef(id: 'dispositif', libelle: 'Dispositif', construire: (ctx) => dispositif),
        OngletDef(id: 'identite', libelle: 'Identité & en-tête', construire: (ctx) => const OngletIdentiteFiscale()),
        OngletDef(id: 'api', libelle: 'API', construire: (ctx) => OngletApiFiscale(compte: _carteEmecef(c))),
        OngletDef(id: 'groupes', libelle: 'Groupes de taxe', construire: (ctx) => const OngletGroupesTaxe()),
        OngletDef(id: 'ticket', libelle: 'Aperçu du ticket', construire: (ctx) => const OngletApercuTicket()),
      ]);
    });
  }
}
