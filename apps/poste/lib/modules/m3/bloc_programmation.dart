import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/bloc_programmation_poste.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m8/facture_sortie_vue.dart' show blocFacturePrestations, champPrestationTarifee;
import 'bloc_commun.dart';
import 'bloc_dossier.dart';
import 'bloc_registre.dart';

/// `m3-bloc-programmation` — « Programmation du bloc » (Direction, 23/11/2026) : les salles d'opération (référentiel en base), les interventions programmées (patient, acte, salle, date, heure, durée prévue, équipe),
/// le taux d'occupation des salles et les textes de consentement.
///
/// Une salle et une personne ne sont jamais sur deux interventions qui se chevauchent : le refus se NOMME (`SALLE_OCCUPEE`, `PERSONNE_OCCUPEE`). Une intervention urgente n'attend ni le créneau de la salle ni le
/// consentement : le fait est signalé, jamais refusé. Les commandes d'écriture sont ABSENTES sans le droit : programmer, annuler et faire signer sont des gestes réservés réglables.
class EcranBlocProgrammation extends StatelessWidget with EcranMaquette {
  const EcranBlocProgrammation({super.key});

  @override
  String get titre => 'Programmation du bloc';

  @override
  String get description => 'Salles d’opération, interventions programmées, équipes, occupation des salles et textes de consentement.';

  @override
  String get regle =>
      'Une salle ou une personne ne peut pas être sur deux interventions qui se chevauchent (deux interventions qui se suivent sont permises). Une annulation se motive et garde la fiche. Une intervention urgente n’attend ni le créneau d’ouverture ni le consentement : c’est signalé, jamais refusé. La plage d’ouverture d’une salle est une donnée de la salle : sans elle, le taux d’occupation est « non calculable », pas zéro. Les textes de consentement sont des propositions à faire valider par le médecin responsable avant usage.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: Listenable.merge([for (final n in [colSallesBloc, colInterventionsBloc, colConsentementsBloc, colTextesConsentementBloc, 'personnel']) c.magasin.collection(n)]),
        builder: (ctx, _) {
          final l = BlocProgrammationPoste.interventions(c.magasin);
          final conflits = blocConflitsExistants(l);
          final jour = iso(c.aujourdhui);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            kpisBloc([
              KpiSigh(libelle: 'Programmées', valeur: nombre(l.where((i) => i['etat'] == blocEtatProgrammee).length), icone: LucideIcons.calendarClock),
              KpiSigh(libelle: 'En cours', valeur: nombre(l.where((i) => i['etat'] == blocEtatEnCours).length), icone: LucideIcons.activity),
              KpiSigh(libelle: 'Aujourd’hui', valeur: nombre(l.where((i) => blocOccupe(i) && i['date'] == jour).length), icone: LucideIcons.calendarDays),
              KpiSigh(
                  libelle: 'Conflits à régler',
                  valeur: nombre(conflits.length),
                  icone: LucideIcons.triangleAlert,
                  ton: conflits.isEmpty ? TonSigh.neutre : TonSigh.danger),
            ]),
            if (conflits.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: NoteSigh(
                      'Après synchronisation, ${conflits.length} chevauchement(s) : ${[for (final x in conflits.take(3)) '${x.cause} entre ${x.premiere['reference']} et ${x.seconde['reference']}'].join(' ; ')}${conflits.length > 3 ? '…' : ''}. Annuler ou déplacer l’une des deux interventions.',
                      key: const Key('bloc:conflits'),
                      ton: TonSigh.danger,
                      icone: LucideIcons.triangleAlert)),
            OngletsSigh(onglets: [
              OngletDef(id: 'programme', libelle: 'Programme', compte: l.length, construire: (_) => _Programme(c: c)),
              OngletDef(id: 'salles', libelle: 'Salles', compte: c.magasin.collection(colSallesBloc).actives.length, construire: (_) => _Salles(c: c)),
              OngletDef(id: 'occupation', libelle: 'Occupation des salles', construire: (_) => _Occupation(c: c)),
              OngletDef(id: 'textes', libelle: 'Textes de consentement', construire: (_) => _Textes(c: c)),
            ]),
          ]);
        });
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PROGRAMME
// ---------------------------------------------------------------------------------------------------------------------------------------------

const _postesChamps = {
  blocPosteOperateur: 'operateurId',
  blocPosteAnesthesie: 'anesthesisteId',
  blocPosteInstrumentation: 'instrumentisteId',
  blocPosteSoinsBloc: 'infirmierId',
};

List<OptionChamp> _optionsPersonnel(Magasin m, {bool vide = false}) => [
      if (vide) const OptionChamp('', '— aucun —'),
      for (final p in trierPar([...m.collection('personnel').actives], (p) => p['nomComplet'])) OptionChamp('${p['id']}', '${p['nomComplet']} — ${p['poste']}'),
    ];

List<ChampDef> _champsProgrammation(Magasin m) => [
      ChampDef(nom: 'patientCode', libelle: 'Patient', type: TypeChamp.select, requis: true, options: optionsPatientsBloc(m)),
      const ChampDef(nom: 'acte', libelle: 'Acte ou intervention prévu', requis: true),
      // La FACTURE DE SORTIE (02/12/2026) : l'acte tarifé de l'intervention, l'anesthésie et les consommables du bloc s'ajoutent à la facture du séjour (ou du patient ambulatoire).
      champPrestationTarifee(m, libelle: 'Acte tarifé de l’intervention (facture de sortie)'),
      champPrestationTarifee(m, nom: 'codeAnesthesie', libelle: 'Anesthésie tarifée (facultatif)'),
      const ChampDef(
          nom: 'consommablesTexte',
          libelle: 'Consommables du bloc facturables (facultatif)',
          type: TypeChamp.textarea,
          lignes: 2,
          col: ColChamp.plein,
          aide: 'Une ligne par consommable : CODE x quantité (le code est celui du référentiel des prix). Un consommable sans code ne se facture pas automatiquement.'),
      ChampDef(
          nom: 'salleId',
          libelle: 'Salle d’opération',
          type: TypeChamp.select,
          requis: true,
          options: [
            for (final s in m.collection(colSallesBloc).actives)
              OptionChamp('${s['id']}', '${s['libelle']}${blocPlageSalle(s) == null ? ' (plage d’ouverture non renseignée)' : ' (${s['ouvertureDebut']}–${s['ouvertureFin']})'}')
          ]),
      const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true, col: ColChamp.tiers),
      champHeure('heure', 'Heure de début', requis: true),
      const ChampDef(nom: 'dureeMinutes', libelle: 'Durée prévue (minutes)', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers),
      const ChampDef(nom: 'urgence', libelle: 'Intervention urgente (ni créneau ni consentement exigés, signalé)', type: TypeChamp.case_, col: ColChamp.plein),
      const ChampDef.section('Équipe d’intervention'),
      ChampDef(nom: 'operateurId', libelle: 'Chirurgien', type: TypeChamp.select, requis: true, options: _optionsPersonnel(m)),
      ChampDef(nom: 'anesthesisteId', libelle: 'Anesthésiste', type: TypeChamp.select, options: _optionsPersonnel(m, vide: true)),
      ChampDef(nom: 'instrumentisteId', libelle: 'Instrumentiste', type: TypeChamp.select, options: _optionsPersonnel(m, vide: true)),
      ChampDef(nom: 'infirmierId', libelle: 'Infirmier de bloc', type: TypeChamp.select, options: _optionsPersonnel(m, vide: true)),
      const ChampDef(nom: 'remarques', libelle: 'Remarques', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ];

Map<String, Object?> _valeursInitiales(Fiche? i) => {
      if (i != null) ...{
        'patientCode': i['patientCode'],
        'acte': i['acte'],
        'codePrestation': i['codePrestation'] ?? '',
        'codeAnesthesie': i['codeAnesthesie'] ?? '',
        'consommablesTexte': ((i['consommables'] as List?) ?? const []).map((c) => '${(c as Map)['code']} x ${(c)['quantite'] ?? 1}').join('\n'),
        'salleId': i['salleId'],
        'date': i['date'],
        'heure': i['heure'],
        'dureeMinutes': '${i['dureeMinutes']}',
        'urgence': i['urgence'] == true,
        'remarques': i['remarques'] ?? '',
        for (final e in blocEquipe(i))
          if (_postesChamps['${e['poste']}'] != null) _postesChamps['${e['poste']}']!: e['personnelId'],
      }
    };

class _Programme extends StatelessWidget {
  const _Programme({required this.c});
  final ContexteEcran c;

  void _saisir(BuildContext ctx, {Fiche? existante}) {
    final defs = _champsProgrammation(c.magasin);
    final ctl = ControleurFormulaire(defs, _valeursInitiales(existante));
    afficherModale<void>(ctx,
        titre: existante == null ? 'Programmer une intervention' : 'Modifier l’intervention',
        sousTitre: existante == null ? 'Les champs marqués d’un astérisque sont obligatoires.' : '${existante['reference']}',
        taille: TailleModale.lg,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('programme:valider'),
                  libelle: existante == null ? 'Programmer' : 'Enregistrer',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    final saisie = <String, Object?>{
                      ...v,
                      'equipe': [
                        for (final e in _postesChamps.entries)
                          if ('${v[e.value] ?? ''}'.isNotEmpty) {'personnelId': v[e.value], 'poste': e.key}
                      ],
                    };
                    final r = BlocProgrammationPoste.programmer(c.magasin, role: c.role, saisie: saisie, modifierId: existante == null ? null : '${existante['id']}');
                    if (r.refus.isNotEmpty) {
                      // Tous les refus sont dits, le premier en titre : la personne corrige en une fois.
                      ToastsSigh.afficher(ctx, '${r.refus.first.code} : ${r.refus.first.motif}',
                          type: TypeToast.erreur,
                          detail: [for (final x in r.refus) if (x == r.refus.first) x.geste else '${x.code} : ${x.motif}'].join('\n'),
                          duree: const Duration(seconds: 12));
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, existante == null ? 'Intervention programmée.' : 'Modifications enregistrées.', type: TypeToast.succes, detail: '${r.fiche!['reference']}');
                    for (final a in r.alertes) {
                      ToastsSigh.afficher(ctx, '${a.code} : ${a.motif}', type: TypeToast.attention, detail: 'Intervention urgente : signalé, non refusé.', duree: const Duration(seconds: 10));
                    }
                  }),
            ]);
  }

  void _etat(BuildContext ctx, Fiche i, String vers) {
    // Spécification Hospitalisation & Bloc (08/12/2026) : une urgence n'est pas refusée faute de CPA ou de check-liste, mais c'est dit.
    final alertes = BlocProgrammationPoste.securiteTransition(c.magasin, i, vers).alertes;
    final refus = BlocProgrammationPoste.changerEtat(c.magasin, i, vers, role: c.role);
    if (refus != null) {
      ToastsSigh.afficher(ctx, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 10));
      return;
    }
    ToastsSigh.afficher(ctx, 'Intervention ${blocEtatLibelle(vers).toLowerCase()}.', type: TypeToast.succes, detail: '${i['reference']}');
    for (final a in alertes) {
      ToastsSigh.afficher(ctx, '${a.code} : ${a.motif}', type: TypeToast.attention, detail: 'Intervention urgente : signalé, non refusé.', duree: const Duration(seconds: 10));
    }
  }

  Future<void> _annuler(BuildContext ctx, Fiche i) async {
    final motif = await confirmerAvecMotif(ctx,
        titre: 'Annuler l’intervention ?',
        message: '${i['reference']} — ${i['patient']} — ${i['acte']}. La fiche est gardée avec son motif ; la salle et l’équipe sont libérées.',
        libelleOk: 'Annuler l’intervention',
        dangereux: true,
        motifObligatoire: false);
    if (motif == null || !ctx.mounted) return;
    final refus = BlocProgrammationPoste.changerEtat(c.magasin, i, blocEtatAnnulee, role: c.role, motif: motif);
    if (refus != null) {
      ToastsSigh.afficher(ctx, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 10));
      return;
    }
    ToastsSigh.afficher(ctx, 'Intervention annulée.', type: TypeToast.attention, detail: '${i['reference']}');
  }

  /// À LA SORTIE DE BLOC (Direction, 02/12/2026) : l'acte tarifé, l'anesthésie et les consommables de l'intervention terminée s'ajoutent à la facture de sortie du SÉJOUR (patient hospitalisé) ;
  /// sans admission, ils se facturent au patient ambulatoire par le même bouton « Établir la facture de sortie ».
  void _factureBloc(BuildContext ctx, Fiche i) => afficherTiroir<void>(ctx,
      titre: 'Facture de sortie du bloc',
      sousTitre: '${i['reference']} — ${i['patient']}',
      largeurMax: 672,
      corps: '${i['admissionId'] ?? ''}'.isNotEmpty
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const NoteSigh('Le patient est hospitalisé : les actes du bloc réalisés s’ajoutent à la facture de sortie du séjour, établie à « Sorties d’hospitalisation » (une seule facture par séjour).',
                  key: Key('bloc:sejour'), icone: LucideIcons.receipt),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: BoutonSigh(libelle: 'Ouvrir les sorties', variante: VarianteBouton.secondaire, onPressed: () => c.aller('m3-sorties'))),
            ])
          : blocFacturePrestations(ctx, c, patientId: i['patientId'], services: const {'bloc'}, cle: const Key('bloc:facture')));

  void _dossier(BuildContext ctx, Fiche i) => afficherTiroir<void>(ctx, titre: '${i['reference']}', sousTitre: 'Dossier opératoire', largeurMax: 720, corps: DossierOperatoireVue(intervention: i));

  @override
  Widget build(BuildContext context) {
    final m = c.magasin;
    final peutProgrammer = gestePeutEcran(c, gesteBlocProgrammer);
    final peutAnnuler = gestePeutEcran(c, gesteBlocAnnuler);
    final lignes = trierPar([...BlocProgrammationPoste.interventions(m)], (i) => '${i['date']} ${i['heure']}');
    return TableauSigh(
      nomExport: 'interventions-bloc',
      colonnes: [
        const ColonneTableau(cle: 'reference', libelle: 'Référence'),
        ColonneTableau(cle: 'date', libelle: 'Date et heure', texte: (r) => '${dateBloc(r['date'])} ${r['heure']}', valeur: (r) => '${r['date']} ${r['heure']}'),
        ColonneTableau(cle: 'dureeMinutes', libelle: 'Durée', texte: (r) => '${r['dureeMinutes']} min', valeur: (r) => r['dureeMinutes'], droite: true),
        const ColonneTableau(cle: 'patient', libelle: 'Patient'),
        const ColonneTableau(cle: 'acte', libelle: 'Acte'),
        const ColonneTableau(cle: 'salle', libelle: 'Salle'),
        ColonneTableau(
            cle: 'equipe',
            libelle: 'Chirurgien',
            valeur: (r) => [for (final e in blocEquipe(r)) if (e['poste'] == blocPosteOperateur) '${e['nom']}'].join(', ')),
        ColonneTableau(
            cle: 'etat',
            libelle: 'État',
            valeur: (r) => blocEtatLibelle(r['etat']),
            rendu: (ctx, r) => BadgeSigh('${blocEtatLibelle(r['etat'])}${r['urgence'] == true ? ' · urgence' : ''}',
                ton: switch ('${r['etat']}') {
                  blocEtatEnCours => TonSigh.info,
                  blocEtatTerminee => TonSigh.succes,
                  blocEtatAnnulee => TonSigh.neutre,
                  _ => TonSigh.navy,
                })),
        ColonneTableau(
            cle: 'consentement',
            libelle: 'Consentement',
            valeur: (r) => BlocProgrammationPoste.consentementValable(m, r['id']) != null ? 'Signé' : 'Non signé',
            rendu: (ctx, r) {
              final ok = BlocProgrammationPoste.consentementValable(m, r['id']) != null;
              return BadgeSigh(ok ? 'Signé' : 'Non signé', ton: ok ? TonSigh.succes : TonSigh.attention);
            }),
      ],
      lignes: lignes,
      messageVide: 'Aucune intervention programmée.',
      // FILTRES AVANCÉS (Direction, 07/12/2026) : période, salle, chirurgien, anesthésiste, type (programmée / urgence), statut.
      filtres: [
        FiltreTableau(
            nom: 'periode',
            libelle: 'Période',
            options: const [OptionChamp('jour', 'Aujourd’hui'), OptionChamp('semaine', 'Sept prochains jours'), OptionChamp('passees', 'Passées')],
            correspond: (r, v) {
              final j = iso(c.aujourdhui);
              final fin = iso(c.aujourdhui.add(const Duration(days: 6)));
              return switch (v) {
                'jour' => blocFiltrerProgrammation([r], du: j, au: j).isNotEmpty,
                'semaine' => blocFiltrerProgrammation([r], du: j, au: fin).isNotEmpty,
                _ => '${r['date'] ?? ''}'.compareTo(j) < 0,
              };
            }),
        FiltreTableau(nom: 'salle', libelle: 'Salle', options: [for (final x in {for (final i in lignes) '${i['salle'] ?? ''}'}.where((x) => x.isNotEmpty)) OptionChamp(x)]),
        FiltreTableau(
            nom: 'chirurgien',
            libelle: 'Chirurgien',
            options: [
              for (final x in {for (final i in lignes) for (final e in blocEquipe(i)) if (e['poste'] == blocPosteOperateur) '${e['nom']}'}) OptionChamp(x)
            ],
            correspond: (r, v) => blocEquipe(r).any((e) => e['poste'] == blocPosteOperateur && '${e['nom']}' == v)),
        FiltreTableau(
            nom: 'anesthesiste',
            libelle: 'Anesthésiste',
            options: [
              for (final x in {for (final i in lignes) for (final e in blocEquipe(i)) if (e['poste'] == blocPosteAnesthesie) '${e['nom']}'}) OptionChamp(x)
            ],
            correspond: (r, v) => blocEquipe(r).any((e) => e['poste'] == blocPosteAnesthesie && '${e['nom']}' == v)),
        FiltreTableau(
            nom: 'urgence',
            libelle: 'Type',
            options: const [OptionChamp('programmee', 'Programmée'), OptionChamp('urgence', 'Urgence')],
            correspond: (r, v) => (r['urgence'] == true) == (v == 'urgence')),
        FiltreTableau(nom: 'etat', libelle: 'Statut', options: [for (final e in blocEtats) OptionChamp(e, blocEtatLibelle(e))]),
      ],
      actions: [
        if (peutProgrammer && m.collection(colSallesBloc).actives.isNotEmpty)
          BoutonSigh(key: const Key('programme:nouvelle'), libelle: 'Programmer une intervention', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _saisir(context)),
        if (peutProgrammer && m.collection(colSallesBloc).actives.isEmpty)
          const Padding(padding: EdgeInsets.only(right: 8), child: BadgeSigh('Créer d’abord une salle (onglet « Salles »)', ton: TonSigh.attention)),
      ],
      actionsLigne: (ctx, r) {
        final etat = '${r['etat']}';
        final ouverte = etat == blocEtatProgrammee || etat == blocEtatEnCours;
        return [
          BoutonIcone(icone: LucideIcons.folderOpen, libelle: 'Dossier opératoire', onPressed: () => _dossier(ctx, r)),
          if (c.droit.editer && etat == blocEtatProgrammee) BoutonIcone(icone: LucideIcons.play, libelle: 'Démarrer', onPressed: () => _etat(ctx, r, blocEtatEnCours)),
          if (c.droit.editer && etat == blocEtatEnCours) BoutonIcone(icone: LucideIcons.circleCheck, libelle: 'Terminer', onPressed: () => _etat(ctx, r, blocEtatTerminee)),
          if (c.droit.editer && etat == blocEtatTerminee) BoutonIcone(icone: LucideIcons.receipt, libelle: 'Facture de sortie du bloc', onPressed: () => _factureBloc(ctx, r)),
          if (peutProgrammer && ouverte) BoutonIcone(icone: LucideIcons.pencil, libelle: 'Modifier', onPressed: () => _saisir(ctx, existante: r)),
          if (peutAnnuler && ouverte) BoutonIcone(icone: LucideIcons.ban, libelle: 'Annuler l’intervention', onPressed: () => _annuler(ctx, r)),
        ];
      },
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// SALLES
// ---------------------------------------------------------------------------------------------------------------------------------------------

const _jours = [OptionChamp('1', 'Lundi'), OptionChamp('2', 'Mardi'), OptionChamp('3', 'Mercredi'), OptionChamp('4', 'Jeudi'), OptionChamp('5', 'Vendredi'), OptionChamp('6', 'Samedi'), OptionChamp('7', 'Dimanche')];

class _Salles extends StatelessWidget {
  const _Salles({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const NoteSigh('La plage d’ouverture et les jours ouverts sont des données de la salle : aucune valeur n’est supposée. Sans plage, la salle accepte toute programmation et son taux d’occupation est « non calculable ».'),
        const SizedBox(height: 12),
        RegistreBloc(
          collection: c.magasin.collection(colSallesBloc),
          entite: 'Salle d’opération',
          prefixeId: 'SAL',
          libelleNouveau: 'Nouvelle salle',
          titreNouveau: 'Nouvelle salle d’opération',
          messageVide: 'Aucune salle d’opération : en créer une pour programmer.',
          taille: TailleModale.md,
          champs: (ctx, ex) => const [
            ChampDef(nom: 'code', libelle: 'Code', requis: true, col: ColChamp.tiers),
            ChampDef(nom: 'libelle', libelle: 'Libellé', requis: true),
            ChampDef(nom: 'ouvertureDebut', libelle: 'Ouverture (HH:MM)', indicatif: 'HH:MM', col: ColChamp.tiers),
            ChampDef(nom: 'ouvertureFin', libelle: 'Fermeture (HH:MM)', indicatif: 'HH:MM', col: ColChamp.tiers),
            ChampDef(nom: 'joursOuverts', libelle: 'Jours ouverts (aucun coché : tous)', type: TypeChamp.multiselect, options: _jours, col: ColChamp.plein),
            ChampDef(nom: 'remarques', libelle: 'Remarques', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
          ],
          avant: (ctx, v, ex) {
            final a = '${v['ouvertureDebut'] ?? ''}'.trim(), b = '${v['ouvertureFin'] ?? ''}'.trim();
            if (a.isEmpty != b.isEmpty) return const BlocRefus('SALLE_PLAGE_INCOMPLETE : renseigner l’ouverture ET la fermeture, ou aucune des deux.');
            if (a.isNotEmpty && blocPlageSalle({'ouvertureDebut': a, 'ouvertureFin': b}) == null) return const BlocRefus('SALLE_PLAGE_INVALIDE : heures au format HH:MM, fermeture après l’ouverture.');
            final code = '${v['code']}'.trim().toLowerCase();
            if (c.magasin.collection(colSallesBloc).actives.any((s) => '${s['code']}'.trim().toLowerCase() == code && s['id'] != ex?['id'])) {
              return const BlocRefus('SALLE_CODE_EN_DOUBLE : ce code désigne déjà une salle.', 'Choisir un autre code.');
            }
            return null;
          },
          transformer: (ctx, v, ex) => {
            ...v,
            'joursOuverts': [for (final j in (v['joursOuverts'] is List ? v['joursOuverts'] as List : const [])) int.tryParse('$j') ?? j],
          },
          colonnes: [
            const ColonneTableau(cle: 'code', libelle: 'Code'),
            const ColonneTableau(cle: 'libelle', libelle: 'Libellé'),
            ColonneTableau(cle: 'plage', libelle: 'Plage d’ouverture', valeur: (r) => blocPlageSalle(r) == null ? 'non renseignée' : '${r['ouvertureDebut']}–${r['ouvertureFin']}'),
            ColonneTableau(
                cle: 'jours',
                libelle: 'Jours',
                valeur: (r) => (r['joursOuverts'] is List && (r['joursOuverts'] as List).isNotEmpty) ? [for (final j in blocJoursOuverts(r).toList()..sort()) _jours[j - 1].libelle.substring(0, 3)].join(' ') : 'tous'),
          ],
        ),
      ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// OCCUPATION
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _Occupation extends StatefulWidget {
  const _Occupation({required this.c});
  final ContexteEcran c;

  @override
  State<_Occupation> createState() => _OccupationState();
}

class _OccupationState extends State<_Occupation> {
  String _periode = 'semaine';

  ({String du, String au}) _bornes(DateTime auj) {
    final j = DateTime(auj.year, auj.month, auj.day);
    switch (_periode) {
      case 'jour':
        return (du: iso(j), au: iso(j));
      case 'mois':
        return (du: iso(DateTime(j.year, j.month, 1)), au: iso(DateTime(j.year, j.month + 1, 0)));
      default:
        final lundi = j.subtract(Duration(days: j.weekday - 1));
        return (du: iso(lundi), au: iso(lundi.add(const Duration(days: 6))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final b = _bornes(c.aujourdhui);
    final interventions = BlocProgrammationPoste.interventions(c.magasin);
    final lignes = <Fiche>[
      for (final s in c.magasin.collection(colSallesBloc).actives)
        () {
          final o = blocOccupation(s, interventions, du: b.du, au: b.au);
          return <String, Object?>{
            'id': s['id'],
            'salle': s['libelle'],
            'plage': blocPlageSalle(s) == null ? 'non renseignée' : '${s['ouvertureDebut']}–${s['ouvertureFin']}',
            'interventions': o.interventions,
            'occupees': o.occupees,
            'ouvertes': o.ouvertes,
            'taux': o.taux,
          };
        }()
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<String>(
              key: const Key('occupation:periode'),
              segments: const [ButtonSegment(value: 'jour', label: Text('Aujourd’hui')), ButtonSegment(value: 'semaine', label: Text('Cette semaine')), ButtonSegment(value: 'mois', label: Text('Ce mois'))],
              selected: {_periode},
              onSelectionChanged: (s) => setState(() => _periode = s.first))),
      const SizedBox(height: 4),
      Text('Du ${dateBloc(b.du)} au ${dateBloc(b.au)}. Taux = minutes d’intervention (programmée, en cours ou terminée, ramenée à la plage d’ouverture) sur minutes d’ouverture ; une annulée ne compte pas.',
          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
      const SizedBox(height: 12),
      TableauSigh(
        nomExport: 'occupation-salles',
        recherche: false,
        colonnes: [
          const ColonneTableau(cle: 'salle', libelle: 'Salle'),
          const ColonneTableau(cle: 'plage', libelle: 'Plage d’ouverture'),
          ColonneTableau(cle: 'interventions', libelle: 'Interventions', droite: true, valeur: (r) => r['interventions']),
          ColonneTableau(cle: 'occupees', libelle: 'Minutes occupées', droite: true, valeur: (r) => r['occupees']),
          ColonneTableau(cle: 'ouvertes', libelle: 'Minutes ouvertes', droite: true, valeur: (r) => r['ouvertes']),
          ColonneTableau(
              cle: 'taux',
              libelle: 'Taux d’occupation',
              droite: true,
              valeur: (r) => r['taux'] ?? -1,
              texte: (r) => r['taux'] == null ? 'non calculable' : '${(r['taux'] as num).toStringAsFixed(1).replaceAll('.', ',')} %'),
        ],
        lignes: lignes,
        messageVide: 'Aucune salle d’opération.',
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// TEXTES DE CONSENTEMENT
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _Textes extends StatelessWidget {
  const _Textes({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const NoteSigh(
            'Le texte lu par le patient vient de cette liste, jamais du code : le logiciel n’en propose aucun. Rédigé en brouillon, il est VALIDÉ par le médecin responsable (geste réservé) : un texte non validé ne peut pas être signé par un patient. Un texte propre à un acte l’emporte sur le texte général ; une nouvelle version prend effet à sa date. Une version validée ou signée ne se réécrit pas : en ajouter une nouvelle.',
            key: Key('textes:note')),
        const SizedBox(height: 12),
        RegistreBloc(
          collection: c.magasin.collection(colTextesConsentementBloc),
          entite: 'Texte de consentement',
          prefixeId: 'TCB',
          libelleNouveau: 'Nouveau texte',
          titreNouveau: 'Nouveau texte de consentement',
          messageVide: 'Aucun texte de consentement : aucun consentement ne peut être signé.',
          valeursInitiales: (_) => const {'validation': blocTexteBrouillon},
          // Le texte est saisi dans l'ÉDITEUR RICHE (Delta JSON, `texteRiche`) ; `texte` en garde la forme BRUTE (empreinte de la signature, recherche, aperçu), recalculée à chaque enregistrement.
          adapterExistante: (f) => '${f['texteRiche'] ?? ''}'.isNotEmpty ? f : {...f, 'texteRiche': texteRicheDepuisTexte('${f['texte'] ?? ''}')},
          transformer: (ctx, saisie, ex) => {...saisie, 'texte': texteRicheEnTexte('${saisie['texteRiche'] ?? ''}'), 'validation': ex?['validation'] ?? blocTexteBrouillon, if (ex != null) ...{for (final k in const ['validePar', 'valideLe', 'valideEmpreinte']) if (ex[k] != null) k: ex[k]}},
          actionsSup: (ctx, r) => [
            if (!blocTexteEstValide(r) && gestePeutEcran(c, gesteBlocValiderTexteConsentement))
              BoutonSigh(
                  key: Key('texte:valider:${r['id']}'),
                  libelle: 'Valider ce texte',
                  icone: LucideIcons.badgeCheck,
                  taille: TailleBouton.sm,
                  onPressed: () async {
                    final ok = await confirmerSigh(ctx,
                        titre: 'Valider ce texte de consentement ?',
                        message: 'Vous attestez, comme détenteur du geste « Valider un texte de consentement éclairé », avoir lu le texte « ${r['code']} » version ${r['version']}. Une version validée ne se réécrit plus : un patient pourra la signer.',
                        libelleOk: 'Valider');
                    if (!ok || !ctx.mounted) return;
                    final refus = BlocProgrammationPoste.validerTexte(c.magasin, r, role: c.role);
                    if (refus != null) {
                      ToastsSigh.afficher(ctx, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste);
                      return;
                    }
                    ToastsSigh.afficher(ctx, 'Texte validé.', type: TypeToast.succes);
                  }),
          ],
          avant: (ctx, v, ex) {
            final tous = c.magasin.collection(colTextesConsentementBloc).actives;
            final riche = texteRicheRefus('${v['texteRiche'] ?? ''}');
            if (riche != null) return BlocRefus('${riche.code} : ${riche.motif}', riche.geste);
            if (ex != null && blocTexteEstValide(ex)) {
              return const BlocRefus('TEXTE_VALIDE_FIGE : ce texte est validé, il ne se réécrit pas.', 'Ajouter une nouvelle version, avec sa date d’effet.');
            }
            if (ex != null && c.magasin.collection(colConsentementsBloc).toutes.any((x) => x['texteId'] == ex['id'])) {
              return const BlocRefus('TEXTE_DEJA_SIGNE : ce texte a déjà été signé, il ne se réécrit pas.', 'Ajouter une nouvelle version, avec sa date d’effet.');
            }
            if (tous.any((t) => t['id'] != ex?['id'] && t['code'] == v['code'] && '${t['version']}' == '${v['version']}')) {
              return const BlocRefus('TEXTE_VERSION_EN_DOUBLE : cette version de ce texte existe déjà.', 'Choisir le numéro de version suivant.');
            }
            return null;
          },
          champs: (ctx, ex) => const [
            ChampDef(nom: 'code', libelle: 'Code du texte', requis: true, col: ColChamp.tiers),
            ChampDef(nom: 'version', libelle: 'Version', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers),
            ChampDef(nom: 'dateEffet', libelle: 'En vigueur le', type: TypeChamp.date, requis: true, col: ColChamp.tiers),
            ChampDef(nom: 'acte', libelle: 'Acte concerné (vide : texte général)', col: ColChamp.plein),
            ChampDef(nom: 'texteRiche', libelle: 'Texte du consentement', type: TypeChamp.texteRiche, lignes: 8, requis: true, col: ColChamp.plein),
          ],
          colonnes: [
            const ColonneTableau(cle: 'code', libelle: 'Code'),
            ColonneTableau(cle: 'version', libelle: 'Version', droite: true, valeur: (r) => r['version']),
            ColonneTableau(cle: 'dateEffet', libelle: 'En vigueur le', texte: (r) => dateBloc(r['dateEffet']), valeur: (r) => '${r['dateEffet']}'),
            ColonneTableau(cle: 'acte', libelle: 'Acte', valeur: (r) => '${r['acte'] ?? ''}'.isEmpty ? 'général' : r['acte']),
            ColonneTableau(cle: 'validation', libelle: 'Statut', valeur: (r) => blocTexteStatutLibelle(r)),
            ColonneTableau(cle: 'texte', libelle: 'Texte', valeur: (r) => '${r['texte']}'.length > 80 ? '${'${r['texte']}'.substring(0, 80)}…' : r['texte']),
          ],
          detail: (ctx, r) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DescListeSigh([
              ('Code', r['code']),
              ('Version', r['version']),
              ('En vigueur le', dateBloc(r['dateEffet'])),
              ('Acte', '${r['acte'] ?? ''}'.isEmpty ? 'général' : r['acte']),
              ('Statut', blocTexteEstValide(r) ? 'Validé le ${dateHeureBloc(r['valideLe'])} par ${r['validePar']}' : 'Brouillon : non signable tant qu’il n’est pas validé'),
            ]),
            // Un texte validé est figé : lecture seule du MÊME composant (jamais d'outils d'édition ici).
            sectionBloc('Texte', EditeurTexteRiche(key: Key('texte:lecture:${r['id']}'), valeur: _texteRicheDe(r), lectureSeule: true, hauteur: 320, libelle: 'Texte du consentement')),
          ]),
          titreDetail: (r) => '${r['code']} — version ${r['version']}',
        ),
      ]);
}

/// Le texte riche d'une fiche de texte de consentement : le Delta enregistré, sinon le texte simple d'avant l'éditeur riche (aucune perte).
String _texteRicheDe(Map<String, Object?> r) => '${r['texteRiche'] ?? ''}'.isNotEmpty ? '${r['texteRiche']}' : texteRicheDepuisTexte('${r['texte'] ?? ''}');
