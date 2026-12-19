import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'ag_commun.dart';
import 'ag_tarif.dart';
import 'ag_rendezvous.dart';
import 'cs_modale.dart' show modaleFormulaire;

// --- m2-domicile ---------------------------------------------------------------------------------------------------------------------------

/// `m2-domicile` — « Consultations & soins à domicile » : seules les prestations de type Domicile (E322 : la maquette montrait les 260
/// consultations), avec le coût additionnel de déplacement (CDCT §10.5).
class EcranDomicile extends StatelessWidget with EcranMaquette {
  const EcranDomicile({super.key});

  @override
  String get titre => 'Consultations & soins à domicile';

  @override
  String get description =>
      'Planification, réalisation et facturation spécifique des prestations réalisées au domicile du patient.';

  @override
  String get regle =>
      'La facturation à domicile applique un coût additionnel de déplacement qui s’ajoute au prix des actes, analyses et médicaments. La facture normalisée est délivrée après règlement.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    List<ChampDef> champs() => [
          const ChampDef.section('Patient et praticien'),
          ChampDef(
              nom: 'patientCode',
              libelle: 'Dossier patient',
              type: TypeChamp.select,
              requis: true,
              col: ColChamp.plein,
              options: optionsPatientsAg(c)),
          ChampDef(
              nom: 'medecin',
              libelle: 'Intervenant',
              type: TypeChamp.select,
              requis: true,
              // À domicile : médecin, infirmier ou sage-femme (Direction, 06/12/2026), soignants habilités ET personnel saisi en RH.
              options: optionsIntervenantsDomicileAg(c)),
          ChampDef(
              nom: 'type',
              libelle: 'Type',
              type: TypeChamp.select,
              requis: true,
              options: [for (final t in agTypesRdv) OptionChamp(t)]),
          const ChampDef.section('Rendez-vous'),
          const ChampDef(
              nom: 'date', libelle: 'Date et heure', type: TypeChamp.dateHeure, requis: true, col: ColChamp.demi),
          // Date et heure, et motif sur UNE rangée (Direction, 01/12/2026).
          const ChampDef(nom: 'motif', libelle: 'Motif', requis: true, col: ColChamp.demi),
          const ChampDef(
              nom: 'diagnostic',
              libelle: 'Diagnostic',
              type: TypeChamp.textarea,
              lignes: 2,
              col: ColChamp.plein),
          champTarifAg(c),
          const ChampDef(
              nom: 'statut',
              libelle: 'Statut',
              type: TypeChamp.select,
              requis: true,
              options: [
                OptionChamp('planifiee', 'Planifiée'),
                OptionChamp('en_cours', 'En cours'),
                OptionChamp('terminee', 'Terminée')
              ]),
          // Les frais de déplacement se CHOISISSENT au référentiel tarifaire (prestation de déplacement en vigueur) ; aucun montant saisi (Direction, 06/12/2026).
          champFraisDeplacementAg(c),
          const ChampDef(nom: 'zone', libelle: 'Zone / quartier d’intervention'),
          const ChampDef(
              nom: 'adresseIntervention', libelle: 'Adresse d’intervention', col: ColChamp.plein),
        ];
    return EcranCrudAg(
      collection: 'consultations',
      entite: 'intervention à domicile',
      entiteP: 'interventions à domicile',
      triInitial: 'date',
      sensInitial: 'desc',
      filtreBase: (r) => r['type'] == 'Domicile',
      colonnes: [
        colDateAg('Date'),
        colPatientAg(),
        const ColonneTableau(cle: 'motif', libelle: 'Prestation'),
        const ColonneTableau(cle: 'medecin', libelle: 'Intervenant'),
        ColonneTableau(cle: 'zone', libelle: 'Zone', texte: (r) => agVrai(r['zone']) ? '${r['zone']}' : '—'),
        ColonneTableau(
            cle: 'tarif',
            libelle: 'Montant',
            droite: true,
            texte: (r) => money(r['tarif'] ?? 0, avecDevise: false)),
        ColonneTableau(
            cle: 'statut',
            libelle: 'Statut',
            texte: (r) => '${r['statut'] ?? ''}',
            rendu: (_, r) => statutBadge(r['statut'])),
      ],
      intro: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const NoteSigh(
                'Cet écran ne présente que les prestations de type Domicile. Les consultations réalisées à la clinique sont gérées depuis l’écran « Consultations ».'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              BoutonSigh(
                  libelle: 'Feuille de route du jour',
                  icone: LucideIcons.route,
                  taille: TailleBouton.sm,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => afficherApercu(ctx, pieceFeuilleDeRouteAg(c, c.aujourdhui))),
              if ((c.donnees?.matrice.peutVoir(c.role, 'm8-facturation') ?? true) && c.droit.editer)
                BoutonSigh(
                    libelle: 'Facturer en caisse',
                    icone: LucideIcons.receipt,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => c.aller('m8-facturation')),
            ]),
          ]),
      kpis: (ctx, rows) {
        final k = agKpisDomicile(rows);
        return [
          kpiAg(k[0], LucideIcons.housePlus, TonSigh.navy),
          kpiAg(k[1], LucideIcons.calendarClock, TonSigh.attention),
          kpiAg(k[2], LucideIcons.circleCheck, TonSigh.succes),
          kpiAg(k[3], LucideIcons.coins, TonSigh.info),
        ];
      },
      ouvrirFormulaire: (ecran, rec) => ouvrirFormulaireAg(ecran,
          collection: 'consultations',
          entite: 'intervention à domicile',
          champs: champs,
          // Aucun montant proposé d'office (06/12/2026) : le tarif se choisit au référentiel, les frais de déplacement se saisissent ou restent vides.
          initial: const {'type': 'Domicile', 'statut': 'planifiee'},
          record: rec,
          transformer: (v, r) => agCompleterPatient({...avecFraisDeplacementAg(c, avecTarifAg(c, v, r), r), 'type': 'Domicile'},
              record: r,
              patients: patientsAg(c),
              existantes: c.magasin.collection('consultations').toutes)),
      detail: (ctx, r) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            detailRendezVousAg(ctx, r),
            if (agVrai(r['zone']) || agVrai(r['fraisDeplacement']) || agVrai(r['compteRendu'])) ...[
              const SizedBox(height: 12),
              DescListeSigh([
                ('Zone', agVrai(r['zone']) ? r['zone'] : '—'),
                ('Frais de déplacement', r['fraisDeplacement'] is num ? '${money(r['fraisDeplacement'])}${agVrai(r['fraisLibelle']) ? ' — ${r['fraisLibelle']}' : ''}' : '—'),
                // Le compte rendu est un document mis en forme (08/12/2026) : lu tel qu'il a été rédigé ; un ancien texte brut s'affiche sans perte.
                ('Compte rendu',
                    agVrai(r['compteRendu'])
                        ? EditeurTexteRiche(key: Key('ag:domicile:compte-rendu:${r['id']}'), valeur: valeurRicheDeFiche(r, 'compteRendu'), lectureSeule: true, hauteur: 320, libelle: 'Compte rendu')
                        : '—'),
              ]),
            ],
          ]),
      etat: imprimerConsultationAg,
      actionsSupp: (ecran, r) => [
        if (c.droit.editer && r['statut'] != 'terminee')
          BoutonIcone(icone: LucideIcons.clipboardCheck, libelle: 'Compte rendu et constantes', onPressed: () => compteRenduDomicileAg(ecran, c, r)),
      ],
    );
  }
}

/// La prestation de DÉPLACEMENT du référentiel tarifaire : lignes de la grille dont le libellé porte « déplacement », au prix en vigueur. Aucune : le champ le dit.
List<Map<String, Object?>> prestationsDeplacementAg(ContexteEcran c) => [
      for (final l in TarifsPoste.grille(c.magasin, aujourdhui: c.aujourdhui))
        if (normaliser(l['libelle']).contains('deplacement') && l['prixNonAssure'] is num) l
    ];

ChampDef champFraisDeplacementAg(ContexteEcran c) {
  final l = prestationsDeplacementAg(c);
  return ChampDef(
      nom: 'fraisCode',
      libelle: 'Frais de déplacement (référentiel tarifaire)',
      type: TypeChamp.select,
      aide: l.isEmpty
          ? 'Aucune prestation de déplacement au référentiel tarifaire : à créer à « Tarifs et prix » (aucun montant n’est saisi ici).'
          : 'Le prix est celui du référentiel en vigueur : il se choisit, il ne se saisit pas.',
      options: [
        const OptionChamp('', '— Sans frais de déplacement —'),
        for (final x in l) OptionChamp('${x['code']}', '${x['libelle']} — ${money(x['prixNonAssure'])}'),
      ]);
}

/// Pose les frais du référentiel choisis ; sans choix, une fiche existante garde ses frais (une pièce ne se réécrit pas), une fiche neuve n'en porte aucun.
Fiche avecFraisDeplacementAg(ContexteEcran c, Fiche v, Fiche? record) {
  final code = '${v['fraisCode'] ?? ''}';
  if (code.isEmpty) return {...v, 'fraisDeplacement': record?['fraisDeplacement']};
  final x = prestationsDeplacementAg(c).where((l) => '${l['code']}' == code).firstOrNull;
  return {...v, 'fraisDeplacement': x?['prixNonAssure'], 'fraisLibelle': x?['libelle']};
}

/// COMPTE RENDU ET CONSTANTES À DOMICILE : le compte rendu s'écrit sur l'intervention (terminée), les constantes entrent au registre des constantes du patient (origine
/// « domicile »). La facturation passe par le circuit de caisse (« Facturer en caisse »), au prix du référentiel.
void compteRenduDomicileAg(BuildContext ecran, ContexteEcran c, Fiche r) {
  modaleFormulaire(ecran,
      titre: 'Compte rendu — intervention à domicile',
      sousTitre: '${r['patient']} — ${texteDateHeureAg(r['date'])}',
      libelleOk: 'Enregistrer et terminer',
      champs: const [
        // DOCUMENT MIS EN FORME (Direction, 08/12/2026) : éditeur riche rétro-compatible (texte brut sous `compteRendu`, Delta sous `compteRenduRiche`).
        ChampDef(nom: 'compteRendu', libelle: 'Compte rendu', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 6, requis: true, col: ColChamp.plein),
        ChampDef.section('Constantes relevées à domicile'),
        ChampDef(nom: 'tension', libelle: 'Tension artérielle', indicatif: '120/80'),
        ChampDef(nom: 'pouls', libelle: 'Pouls (bpm)', type: TypeChamp.nombre),
        ChampDef(nom: 'temperature', libelle: 'Température (°C)', type: TypeChamp.nombre),
        ChampDef(nom: 'spo2', libelle: 'SpO₂ (%)', type: TypeChamp.nombre),
        ChampDef(nom: 'glycemie', libelle: 'Glycémie (g/L)', type: TypeChamp.nombre),
      ],
      valider: (v) {
        final m = c.magasin;
        final maintenant = c.aujourdhui.toIso8601String();
        final cst = {
          for (final k in ['tension', 'pouls', 'temperature', 'spo2', 'glycemie'])
            if (agVrai(v[k])) k: k == 'tension' ? '${v[k]}' : (num.tryParse('${v[k]}'.replaceAll(',', '.')) ?? v[k])
        };
        m.collection('consultations').mettreAJour(r['id'], {'compteRendu': '${v['compteRendu']}'.trim(), 'compteRenduRiche': v['compteRenduRiche'], 'statut': 'terminee', 'termineeLe': maintenant, 'constantesDomicile': cst});
        if (cst.isNotEmpty) {
          m.collection('constantes').inserer({
            'reference': numeroSuivant('patients.constantes', date: maintenant, existants: m.collection('constantes').toutes),
            'patientId': r['patientId'],
            'patientCode': r['patientCode'],
            'patient': r['patient'],
            'dateHeure': maintenant,
            ...cst,
            'releveePar': '${r['medecin'] ?? acteur(c).nom}',
            'origine': 'domicile',
            'consultationId': r['id'],
            'statut': 'actif',
          });
        }
        ToastsSigh.afficher(ecran, 'Intervention terminée — compte rendu enregistré.', type: TypeToast.succes, detail: cst.isEmpty ? null : 'Constantes ajoutées au dossier du patient.');
        return null;
      });
}

/// LA FEUILLE DE ROUTE du jour : par intervenant, les interventions à domicile triées par zone puis heure (`agFeuilleDeRoute`).
PieceA4 pieceFeuilleDeRouteAg(ContexteEcran c, DateTime jour) {
  final f = agFeuilleDeRoute(c.magasin.collection('consultations').actives, iso(jour));
  return PieceA4(
    titre: 'Feuille de route — soins à domicile',
    sousTitre: dateFR(jour),
    reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
    utilisateur: acteur(c).nom,
    edite: c.aujourdhui,
    cartouche: [('Jour', dateFR(jour)), ('Interventions', '${f.values.fold<int>(0, (n, l) => n + l.length)}')],
    blocs: [
      if (f.isEmpty) const BlocTexte('Aucune intervention à domicile prévue ce jour.', italique: true),
      for (final e in f.entries) ...[
        BlocTexte('Intervenant : ${e.key}', gras: true),
        BlocTableau(TableauEtat(colonnes: [
          ColonneEtat(libelle: 'Heure', valeur: (r) => texteDateHeureAg(r['date'])),
          ColonneEtat(libelle: 'Zone', valeur: (r) => agVrai(r['zone']) ? r['zone'] : '—'),
          ColonneEtat(libelle: 'Patient', valeur: (r) => '${r['patient'] ?? ''} — ${r['patientCode'] ?? ''}'),
          ColonneEtat(libelle: 'Adresse', valeur: (r) => agVrai(r['adresseIntervention']) ? r['adresseIntervention'] : '—'),
          ColonneEtat(libelle: 'Prestation', valeur: (r) => r['motif']),
        ], lignes: e.value)),
      ],
    ],
    signatures: const [Signature('L’intervenant', mention: 'Signature')],
  );
}

// --- m2-registre-appels --------------------------------------------------------------------------------------------------------------------

/// `m2-registre-appels` — appels entrants et sortants relevés au standard (rendez-vous, résultats, suivi). Un appel saisi à la main reçoit la
/// référence suivante de la série (E327) ; sa date proposée est l'instant présent (E323).
class EcranRegistreAppels extends StatelessWidget with EcranMaquette {
  const EcranRegistreAppels({super.key});

  @override
  String get titre => 'Registre des appels';

  @override
  String get description =>
      'Appels entrants et sortants liés à la prise de rendez-vous, aux résultats et au suivi des patients.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    List<ChampDef> champs() => [
          const ChampDef(
              nom: 'dateHeure',
              libelle: 'Date et heure',
              type: TypeChamp.dateHeure,
              requis: true),
          const ChampDef(
              nom: 'sens',
              libelle: 'Sens de l’appel',
              type: TypeChamp.select,
              requis: true,
              options: [OptionChamp('entrant', 'Entrant'), OptionChamp('sortant', 'Sortant')]),
          const ChampDef(nom: 'interlocuteur', libelle: 'Interlocuteur', requis: true),
          const ChampDef(nom: 'telephone', libelle: 'Téléphone', type: TypeChamp.tel),
          ChampDef(
              nom: 'objet',
              libelle: 'Objet de l’appel',
              type: TypeChamp.select,
              requis: true,
              col: ColChamp.plein,
              options: [for (final o in agObjetsAppel) OptionChamp(o)]),
          const ChampDef(nom: 'agent', libelle: 'Traité par', requis: true),
          ChampDef(
              nom: 'suite',
              libelle: 'Suite donnée',
              type: TypeChamp.select,
              options: [for (final o in agSuitesAppel) OptionChamp(o)]),
          // Le statut de l'appel (Direction, 06/12/2026) : « converti en rendez-vous » ne se choisit pas, il naît de la conversion.
          const ChampDef(
              nom: 'statutAppel',
              libelle: 'Statut',
              type: TypeChamp.select,
              options: [OptionChamp('a_traiter', 'À traiter'), OptionChamp('traite', 'Traité')]),
          const ChampDef(
              nom: 'observations',
              libelle: 'Observations',
              type: TypeChamp.textarea,
              lignes: 2,
              col: ColChamp.plein),
        ];
    String sens(Fiche r) => r['sens'] == 'entrant' ? 'Entrant' : 'Sortant';
    return EcranCrudAg(
      collection: 'appels',
      entite: 'appel',
      entiteP: 'appels',
      triInitial: 'dateHeure',
      sensInitial: 'desc',
      taillePage: 15,
      colonnes: [
        colReferenceAg(),
        ColonneTableau(
            cle: 'dateHeure',
            libelle: 'Date et heure',
            sansCoupure: true,
            valeur: (r) => agDate(r['dateHeure'])?.millisecondsSinceEpoch,
            texte: (r) => texteDateHeureAg(r['dateHeure'])),
        ColonneTableau(
            cle: 'sens',
            libelle: 'Sens',
            texte: sens,
            rendu: (_, r) => BadgeSigh(sens(r),
                ton: r['sens'] == 'entrant' ? TonSigh.info : TonSigh.succes)),
        const ColonneTableau(cle: 'interlocuteur', libelle: 'Interlocuteur'),
        const ColonneTableau(cle: 'telephone', libelle: 'Téléphone', sansCoupure: true),
        const ColonneTableau(cle: 'objet', libelle: 'Objet'),
        const ColonneTableau(cle: 'agent', libelle: 'Traité par'),
        const ColonneTableau(cle: 'suite', libelle: 'Suite donnée'),
        ColonneTableau(
            cle: 'statutAppel',
            libelle: 'Statut',
            valeur: (r) => agStatutAppel(r),
            texte: (r) => agLibelleStatutAppel(agStatutAppel(r)),
            rendu: (_, r) => BadgeSigh(agLibelleStatutAppel(agStatutAppel(r)),
                ton: switch (agStatutAppel(r)) { 'traite' => TonSigh.succes, 'converti' => TonSigh.info, _ => TonSigh.attention })),
      ],
      filtres: [
        FiltreTableau(
            nom: 'statutAppel',
            libelle: 'Statut',
            options: [for (final s in agStatutsAppel) OptionChamp(s.code, s.libelle)],
            correspond: (r, v) => agStatutAppel(r) == v),
        const FiltreTableau(nom: 'sens', libelle: 'Sens', options: [
          OptionChamp('entrant', 'Entrant'),
          OptionChamp('sortant', 'Sortant')
        ]),
        FiltreTableau(
            nom: 'objet', libelle: 'Objet', options: [for (final o in agObjetsAppel) OptionChamp(o)]),
      ],
      kpis: (ctx, rows) {
        final k = agKpisAppels(rows);
        return [
          kpiAg(k[0], LucideIcons.phone, TonSigh.navy),
          kpiAg(k[1], LucideIcons.phoneIncoming, TonSigh.info),
          kpiAg(k[2], LucideIcons.phoneOutgoing, TonSigh.succes),
          kpiAg(k[3], LucideIcons.phoneCall, TonSigh.attention),
        ];
      },
      ouvrirFormulaire: (ecran, rec) => ouvrirFormulaireAg(ecran,
          collection: 'appels',
          entite: 'appel',
          champs: champs,
          initial: {
            'dateHeure': agIsoLocal(c.aujourdhui),
            'sens': 'entrant',
            'agent': acteur(c).nom
          },
          record: rec,
          prefixe: 'APP',
          transformer: (v, r) => agCompleterAppel(v,
              record: r, existantes: c.magasin.collection('appels').toutes)),
      detail: (ctx, r) => DescListeSigh([
        ('Référence', r['reference']),
        ('Date et heure', texteDateHeureAg(r['dateHeure'])),
        ('Sens', sens(r)),
        ('Interlocuteur', r['interlocuteur']),
        ('Téléphone', r['telephone']),
        ('Objet', r['objet']),
        ('Traité par', r['agent']),
        ('Suite donnée', agVrai(r['suite']) ? r['suite'] : '—'),
        ('Statut', agLibelleStatutAppel(agStatutAppel(r))),
        if (agVrai(r['rdvReference'])) ('Rendez-vous', r['rdvReference']),
        ('Observations', agVrai(r['observations']) ? r['observations'] : '—'),
      ]),
      actionsSupp: (ecran, r) => [
        if (c.droit.editer && agRefusConvertirAppel(r) == null)
          BoutonIcone(icone: LucideIcons.calendarPlus, libelle: 'Convertir en rendez-vous', onPressed: () => convertirAppelEnRdvAg(ecran, c, r)),
        // « Déclencher une ambulance » : l'écran des interventions d'ambulance (administration) ; absent s'il est fermé au profil.
        if (c.ouvre?.call('m13-ambulance') ?? false)
          BoutonIcone(icone: LucideIcons.ambulance, libelle: 'Déclencher une ambulance', onPressed: () => c.aller('m13-ambulance')),
      ],
    );
  }
}

/// CONVERTIR UN APPEL EN RENDEZ-VOUS : le rendez-vous naît par la règle de l'agenda (`agNouveauRendezVous`), l'appel garde le lien (`rdvId`) et passe « converti ».
/// Un appel déjà converti ne se convertit plus (refus nommé, commande absente).
void convertirAppelEnRdvAg(BuildContext ecran, ContexteEcran c, Fiche appel) {
  final refus = agRefusConvertirAppel(appel);
  if (refus != null) {
    ToastsSigh.afficher(ecran, refus.message, type: TypeToast.erreur);
    return;
  }
  final champs = <ChampDef>[
    ChampDef(nom: 'patientCode', libelle: 'Dossier patient', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: optionsPatientsAg(c)),
    ChampDef(nom: 'medecin', libelle: 'Praticien', type: TypeChamp.select, requis: true, options: optionsMedecinsAg(c)),
    const ChampDef(nom: 'type', libelle: 'Nature', type: TypeChamp.select, requis: true, options: [OptionChamp('Consultation'), OptionChamp('Contrôle'), OptionChamp('Urgence')]),
    const ChampDef(nom: 'date', libelle: 'Date et heure', type: TypeChamp.dateHeure, requis: true),
    const ChampDef(nom: 'motif', libelle: 'Motif', requis: true),
    champTarifAg(c, libelle: 'Tarif prévu (référentiel tarifaire)'),
  ];
  modaleFormulaire(ecran,
      titre: 'Convertir l’appel en rendez-vous',
      sousTitre: '${appel['reference'] ?? ''} — ${appel['interlocuteur'] ?? ''}',
      libelleOk: 'Enregistrer le rendez-vous',
      champs: champs,
      initial: {'type': 'Consultation', 'date': agIsoLocal(c.aujourdhui), 'motif': '${appel['objet'] ?? ''}'},
      valider: (v) {
        final m = c.magasin;
        final col = m.collection('consultations');
        final r = agNouveauRendezVous(avecTarifAg(c, v), patients: patientsAg(c), existantes: col.toutes);
        final ins = col.inserer(r, prefixe: 'CON');
        m.collection('appels').mettreAJour(appel['id'], agPatchAppelConverti(ins.fiche, acteur(c).nom, c.aujourdhui));
        ToastsSigh.afficher(ecran, 'Rendez-vous ${ins.fiche['reference'] ?? ''} enregistré depuis l’appel.', type: TypeToast.succes);
        return null;
      });
}

// --- m2-agenda-medecin ---------------------------------------------------------------------------------------------------------------------

/// `m2-agenda-medecin` — une VUE du registre des consultations, filtrée sur UN praticien (la donnée n'existe qu'une fois). Un médecin connecté s'ouvre
/// sur son propre agenda.
class EcranAgendaMedecin extends StatefulWidget with EcranMaquette {
  const EcranAgendaMedecin({super.key});

  @override
  String get titre => 'Agenda du médecin';

  @override
  String get description =>
      'Les consultations d’un praticien — passées, du jour et à venir — lues depuis le registre.';

  @override
  String get regle =>
      'Une VUE du registre des consultations, filtrée sur UN praticien : la donnée n’existe qu’une fois. Un médecin connecté s’ouvre sur son propre agenda.';

  @override
  State<EcranAgendaMedecin> createState() => _EtatAgendaMedecin();
}

class _EtatAgendaMedecin extends State<EcranAgendaMedecin> {
  ControleurFormulaire? _f;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_f != null) return;
    final c = ContexteEcran.of(context);
    final med = medecinsAg(c);
    final moi = med.where((a) => a['nomComplet'] == acteur(c).nom).firstOrNull;
    _f = ControleurFormulaire([
      ChampDef(
          nom: 'praticien',
          libelle: 'Praticien',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.tiers,
          options: [
            for (final a in med)
              OptionChamp('${a['nomComplet']}', '${a['nomComplet']} — ${a['poste'] ?? ''}')
          ])
    ], {
      if (moi != null) 'praticien': '${moi['nomComplet']}'
    })
      ..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('consultations');
    final plages = c.magasin.collection(colPlagesBloqueesAg);
    return ListenableBuilder(
        listenable: Listenable.merge([col, plages]),
        builder: (context, _) {
          final nom = '${_f!['praticien'] ?? ''}';
          // Le LIEU de chaque intervention (cabinet, hospitalisation, domicile) et la plage bloquée qui la recouvre, LUS (`ag_suivi.dart`).
          final rows = [
            for (final r in agAgendaDuMedecin(col.actives, nom))
              {...r, 'lieu': agLieuIntervention(r), 'plageBloquee': agPlageBloquee(nom, r['date'], plages.actives)?['motif']}
          ];
          final bloquees = trierPar([for (final p in plages.actives) if (p['praticien'] == nom) p], (p) => p['debut'], descendant: true);
          final k = agKpisAgendaMedecin(rows, c.aujourdhui);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CarteSigh(child: FormulaireSigh(controleur: _f!)),
            const SizedBox(height: 16),
            KpiGrilleSigh(kpis: [
              kpiAg(k[0], LucideIcons.stethoscope, TonSigh.navy),
              kpiAg(k[1], LucideIcons.calendar,
                  rows.any((r) => agDebutTexte(r['date'], 10) == iso(c.aujourdhui))
                      ? TonSigh.attention
                      : TonSigh.neutre),
              kpiAg(k[2], LucideIcons.calendarPlus, TonSigh.info),
              kpiAg(k[3], LucideIcons.circleCheck, TonSigh.succes),
            ]),
            const SizedBox(height: 16),
            TableauSigh(
              titre: 'Agenda — $nom',
              lignes: rows,
              taillePage: 12,
              nomExport: 'agenda-medecin',
              messageVide: 'Aucune consultation au registre pour ce praticien.',
              filtres: [
                FiltreTableau(nom: 'lieu', libelle: 'Lieu', options: [for (final l in agLieux) OptionChamp(l.code, l.libelle)]),
              ],
              actions: [
                if (c.droit.editer && nom.isNotEmpty)
                  BoutonSigh(libelle: 'Bloquer une plage', icone: LucideIcons.lockKeyhole, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _bloquer(context, c, nom)),
                BoutonSigh(
                    libelle: 'Agenda (PDF)',
                    icone: LucideIcons.fileDown,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => telechargerPdf(context, _piece(c, nom, rows, bloquees))),
              ],
              colonnes: [
                ColonneTableau(
                    cle: 'lieu',
                    libelle: 'Lieu',
                    texte: (r) => agLibelleLieu(r['lieu']),
                    rendu: (_, r) => BadgeSigh(agLibelleLieu(r['lieu']),
                        ton: switch (r['lieu']) { 'domicile' => TonSigh.succes, 'hospitalisation' => TonSigh.navy, _ => TonSigh.info })),
                ColonneTableau(
                    cle: 'date',
                    libelle: 'Date et heure',
                    valeur: (r) => '${r['date']}',
                    texte: (r) => texteDateHeureAg(r['date'])),
                ColonneTableau(
                    cle: 'patient',
                    libelle: 'Patient',
                    texte: (r) =>
                        '${r['patient']} — ${agVrai(r['patientCode']) ? r['patientCode'] : '—'}'),
                const ColonneTableau(cle: 'motif', libelle: 'Motif'),
                ColonneTableau(
                    cle: 'type',
                    libelle: 'Type',
                    texte: (r) => '${agVrai(r['type']) ? r['type'] : 'Consultation'}',
                    rendu: (_, r) => BadgeSigh('${agVrai(r['type']) ? r['type'] : 'Consultation'}',
                        ton: agEstUrgent(r) ? TonSigh.danger : TonSigh.neutre)),
                ColonneTableau(
                    cle: 'statut',
                    libelle: 'État',
                    texte: (r) => '${r['statut'] ?? ''}${agVrai(r['plageBloquee']) ? ' — plage bloquée' : ''}',
                    rendu: (_, r) => Row(mainAxisSize: MainAxisSize.min, children: [
                          statutBadge(r['statut']),
                          if (agVrai(r['plageBloquee'])) ...[const SizedBox(width: 4), BadgeSigh('Plage bloquée', ton: TonSigh.danger)],
                        ])),
              ],
            ),
            const SizedBox(height: 16),
            TableauSigh(
              titre: 'Plages bloquées — $nom',
              lignes: bloquees,
              taillePage: 8,
              nomExport: 'plages-bloquees',
              proposerImport: false,
              messageVide: 'Aucune plage bloquée pour ce praticien.',
              colonnes: [
                ColonneTableau(cle: 'debut', libelle: 'Début', texte: (p) => texteDateHeureAg(p['debut'])),
                ColonneTableau(cle: 'fin', libelle: 'Fin', texte: (p) => texteDateHeureAg(p['fin'])),
                const ColonneTableau(cle: 'motif', libelle: 'Motif'),
                ColonneTableau(cle: 'bloqueePar', libelle: 'Bloquée par', texte: (p) => '${p['bloqueePar'] ?? ''}'),
              ],
              actionsLigne: (ctx, p) => [
                // Débloquer = ARCHIVER (RG-14) : la plage reste lisible aux archives, le geste s'annule.
                if (c.droit.annuler)
                  BoutonIcone(
                      icone: LucideIcons.lockOpen,
                      libelle: 'Débloquer (archiver)',
                      onPressed: () => ToastsSigh.afficher(ctx, 'Plage débloquée (archivée).', type: TypeToast.succes, annuler: plages.archiver(p['id']))),
              ],
            ),
          ]);
        });
  }

  void _bloquer(BuildContext ecran, ContexteEcran c, String praticien) {
    modaleFormulaire(ecran,
        titre: 'Bloquer une plage — $praticien',
        sousTitre: 'Aucun rendez-vous ne devrait y être pris ; ceux qui s’y trouvent déjà sont signalés.',
        libelleOk: 'Bloquer',
        initial: {'debut': agIsoLocal(c.aujourdhui), 'fin': agIsoLocal(c.aujourdhui.add(const Duration(hours: 1)))},
        champs: const [
          ChampDef(nom: 'debut', libelle: 'Début', type: TypeChamp.dateHeure, requis: true),
          ChampDef(nom: 'fin', libelle: 'Fin', type: TypeChamp.dateHeure, requis: true),
          ChampDef(nom: 'motif', libelle: 'Motif (congé, bloc, formation…)', requis: true, col: ColChamp.plein),
        ],
        valider: (v) {
          final col = c.magasin.collection(colPlagesBloqueesAg);
          try {
            col.inserer(
                agBloquerPlage(
                    praticien: praticien,
                    debut: '${v['debut'] ?? ''}',
                    fin: '${v['fin'] ?? ''}',
                    motif: '${v['motif'] ?? ''}',
                    plagesExistantes: col.actives,
                    agent: acteur(c).nom,
                    maintenant: c.aujourdhui),
                prefixe: 'PLB');
          } on RefusAg catch (r) {
            return r.message;
          }
          ToastsSigh.afficher(ecran, 'Plage bloquée.', type: TypeToast.succes);
          return null;
        });
  }

  PieceA4 _piece(ContexteEcran c, String nom, List<Fiche> rows, List<Fiche> bloquees) => PieceA4(
        titre: 'Agenda du médecin',
        sousTitre: nom,
        reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
        utilisateur: acteur(c).nom,
        edite: c.aujourdhui,
        cartouche: [('Praticien', nom), ('Interventions', '${rows.length}'), ('Plages bloquées', '${bloquees.length}')],
        blocs: [
          BlocTableau(TableauEtat(colonnes: [
            ColonneEtat(libelle: 'Date et heure', valeur: (r) => texteDateHeureAg(r['date'])),
            ColonneEtat(libelle: 'Lieu', valeur: (r) => agLibelleLieu(r['lieu'])),
            ColonneEtat(libelle: 'Patient', valeur: (r) => '${r['patient'] ?? ''}'),
            ColonneEtat(libelle: 'Motif', valeur: (r) => r['motif']),
            ColonneEtat(libelle: 'État', valeur: (r) => r['statut']),
          ], lignes: trierPar(rows, (r) => '${r['date']}'))),
          if (bloquees.isNotEmpty) ...[
            const BlocTexte('Plages bloquées', gras: true),
            BlocTableau(TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Début', valeur: (p) => texteDateHeureAg(p['debut'])),
              ColonneEtat(libelle: 'Fin', valeur: (p) => texteDateHeureAg(p['fin'])),
              ColonneEtat(libelle: 'Motif', valeur: (p) => p['motif']),
            ], lignes: bloquees)),
          ],
        ],
      );
}

/// Les plages bloquées des agendas (collection créée à l'usage ; sa déclaration au magasin et à la synchronisation est un hunk hors zone).
const colPlagesBloqueesAg = 'plagesBloquees';
