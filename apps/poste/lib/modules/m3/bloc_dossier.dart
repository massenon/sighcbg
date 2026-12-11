import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/bloc_programmation_poste.dart';
import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/prestations_sejour_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'bloc_commun.dart';


/// `m3-bloc-dossier` — « Dossier opératoire » (Direction, 23/11/2026, repris le 24/11/2026 : image 155, l'écran était vide). Tout ce qui entoure UNE intervention :
///  * SANS intervention choisie : le sélecteur du kit (recherche par patient, filtres par période, salle et statut) liste les interventions programmées et récentes avec la complétude de leur dossier ;
///    sans intervention, un état vide utile offre « Programmer » (absent sans le droit) ;
///  * AVEC une intervention : l'en-tête (patient, âge, allergies en alerte, acte, salle, équipe, état, commandes selon les droits, complétude) puis trois onglets, Pré-opératoire, Per-opératoire
///    et Post-opératoire ; chaque étape est une carte (état, fiche lue, bouton vers l'écran qui la porte, absent sans le droit d'écran).
/// Le dossier LIT les fiches des écrans existants : rien n'est copié, la lecture n'écrit rien. Une étape manquante est SIGNALÉE (pastille), jamais bloquante : la seule règle qui bloque est celle
/// du démarrage (`CONSENTEMENT_REQUIS`, sauf urgence). Le CONSENTEMENT ÉLECTRONIQUE se signe ici : le texte validé en vigueur (en base, versionné par date) est lu, puis signé par le patient ou son
/// représentant (nom, date, empreinte). Le type de document « Consentement éclairé » est celui de la gestion documentaire : sa lecture exige les mêmes catégories sensibles.
class EcranBlocDossier extends StatefulWidget with EcranMaquette {
  const EcranBlocDossier({super.key});

  @override
  String get titre => 'Dossier opératoire';

  @override
  String get description => 'Pré, per et post-opératoire d’une intervention : consentement signé, consultation pré-anesthésique, check-listes, comptes rendus.';

  @override
  State<EcranBlocDossier> createState() => _EcranBlocDossierState();
}

/// Les collections que lit le dossier (le dossier se redessine dès que l'une change).
const List<String> _collectionsDossier = [
  colInterventionsBloc,
  colConsentementsBloc,
  colTextesConsentementBloc,
  colSallesBloc,
  'cpa',
  'checklistsBloc',
  'crAnesthesie',
  'crOperatoires',
  'demandesAnalyses',
  'constantes',
  'admissions',
  'releves',
  'ordonnances',
  'patients',
];

/// Le parcours d'une intervention, lu du magasin (aucune écriture).
List<EtapeParcoursBloc> parcoursDe(Magasin m, Fiche i) => blocParcoursOperatoire(i,
    consentements: m.collection(colConsentementsBloc).actives,
    cpa: m.collection('cpa').actives,
    checklists: m.collection('checklistsBloc').actives,
    cra: m.collection('crAnesthesie').actives,
    cro: m.collection('crOperatoires').actives,
    demandesAnalyses: m.collection('demandesAnalyses').actives,
    constantes: m.collection('constantes').actives,
    admissions: m.collection('admissions').actives,
    releves: m.collection('releves').actives,
    ordonnances: m.collection('ordonnances').actives);

TonSigh _tonEtat(String etat) => switch (etat) {
      blocEtapeFaite => TonSigh.succes,
      blocEtapeEnCours => TonSigh.info,
      blocEtapeManquante => TonSigh.attention,
      _ => TonSigh.neutre,
    };

IconData _iconeEtat(String etat) => switch (etat) {
      blocEtapeFaite => LucideIcons.check,
      blocEtapeEnCours => LucideIcons.clock,
      blocEtapeManquante => LucideIcons.triangleAlert,
      _ => LucideIcons.circleDashed,
    };

TonSigh _tonIntervention(Object? etat) => switch ('$etat') {
      blocEtatEnCours => TonSigh.info,
      blocEtatTerminee => TonSigh.succes,
      blocEtatAnnulee => TonSigh.neutre,
      _ => TonSigh.navy,
    };

class _EcranBlocDossierState extends State<EcranBlocDossier> {
  String? _id;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([for (final n in _collectionsDossier) m.collection(n)]),
        builder: (ctx, _) {
          final choisie = _id == null ? null : m.collection(colInterventionsBloc).parId(_id);
          if (choisie != null) {
            return KeyedSubtree(key: ValueKey('dossier-bloc:${choisie['id']}'), child: DossierOperatoireVue(intervention: choisie, alChanger: () => setState(() => _id = null)));
          }
          return _Selecteur(c: c, alChoisir: (id) => setState(() => _id = id));
        });
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Sans intervention choisie : le sélecteur
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _Selecteur extends StatelessWidget {
  const _Selecteur({required this.c, required this.alChoisir});
  final ContexteEcran c;
  final void Function(String id) alChoisir;

  @override
  Widget build(BuildContext context) {
    final m = c.magasin;
    final jour = iso(c.aujourdhui);
    final toutes = BlocProgrammationPoste.interventions(m);
    final lignes = <Fiche>[
      for (final i in toutes)
        () {
          final k = blocCompletudeParcours(parcoursDe(m, i));
          final date = '${i['date'] ?? ''}';
          return <String, Object?>{
            ...i,
            'periode': date == jour ? 'aujourdhui' : (date.compareTo(jour) > 0 ? 'avenir' : 'passees'),
            'dateHeure': '$date ${i['heure'] ?? ''}',
            'chirurgien': [for (final e in blocEquipe(i)) if (e['poste'] == blocPosteOperateur) '${e['nom']}'].join(', '),
            'equipeTexte': [for (final e in blocEquipe(i)) '${e['nom']}'].join(', '),
            'etatLibelle': '${blocEtatLibelle(i['etat'])}${i['urgence'] == true ? ' · urgence' : ''}',
            'faites': k.faites,
            'attendues': k.total,
            'manquantes': k.manquantes,
            'pourcent': k.pourcent,
          };
        }()
    ];
    int nb(bool Function(Fiche) f) => toutes.where(f).length;
    final peutProgrammer = gestePeutEcran(c, gesteBlocProgrammer) && (c.ouvre?.call('m3-bloc-programmation') ?? true);
    return FicheSansSelectionSigh(
      titre: 'Choisir une intervention',
      lignes: lignes,
      alChoisir: alChoisir,
      nomExport: 'dossiers-operatoires',
      libelleRecherche: 'Rechercher par patient, acte, salle ou référence…',
      triInitial: 'dateHeure',
      sensInitial: 'desc',
      taillePage: 8,
      kpis: [
        KpiSigh(libelle: 'Programmées', valeur: nombre(nb((i) => i['etat'] == blocEtatProgrammee)), icone: LucideIcons.calendarClock, ton: TonSigh.navy),
        KpiSigh(libelle: 'En cours', valeur: nombre(nb((i) => i['etat'] == blocEtatEnCours)), icone: LucideIcons.activity, ton: TonSigh.info),
        KpiSigh(libelle: 'Dossiers à compléter', valeur: nombre(lignes.where((l) => l['etat'] != blocEtatAnnulee && (l['manquantes'] as int) > 0).length), icone: LucideIcons.triangleAlert, ton: TonSigh.attention),
      ],
      videMessage: 'Aucune intervention programmée.',
      videIndice: 'Le dossier opératoire d’une intervention s’ouvre dès qu’elle est programmée au bloc.',
      videIcone: LucideIcons.folderOpen,
      videActions: [
        if (peutProgrammer) BoutonSigh(key: const Key('dossier:vide-programmer'), libelle: 'Programmer', icone: LucideIcons.calendarPlus, onPressed: () => c.aller('m3-bloc-programmation')),
      ],
      filtres: [
        FiltreTableau(nom: 'periode', libelle: 'Date', options: const [OptionChamp('aujourdhui', 'Aujourd’hui'), OptionChamp('avenir', 'À venir'), OptionChamp('passees', 'Passées')]),
        FiltreTableau(nom: 'salleId', libelle: 'Salle', options: [for (final s in m.collection(colSallesBloc).actives) OptionChamp('${s['id']}', '${s['libelle'] ?? s['code']}')]),
        FiltreTableau(nom: 'etat', libelle: 'Statut', options: [for (final e in blocEtats) OptionChamp(e, blocEtatLibelle(e))]),
      ],
      colonnes: [
        ColonneTableau(
            cle: 'patient',
            libelle: 'Patient',
            texte: (r) => '${r['patient']} ${r['patientCode']}',
            rendu: (_, r) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${r['patient']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, color: JetonsShell.slate900)),
                  Text('${r['patientCode']}', style: const TextStyle(fontSize: 12, color: JetonsShell.slate500)),
                ])),
        const ColonneTableau(cle: 'acte', libelle: 'Intervention'),
        ColonneTableau(cle: 'dateHeure', libelle: 'Date et heure', texte: (r) => '${dateBloc(r['date'])} ${r['heure']}', valeur: (r) => '${r['date']} ${r['heure']}'),
        const ColonneTableau(cle: 'salle', libelle: 'Salle'),
        const ColonneTableau(cle: 'equipeTexte', libelle: 'Équipe'),
        ColonneTableau(
            cle: 'etatLibelle',
            libelle: 'Statut',
            rendu: (_, r) => BadgeSigh('${r['etatLibelle']}', ton: _tonIntervention(r['etat']))),
        ColonneTableau(
            cle: 'pourcent',
            libelle: 'Dossier',
            valeur: (r) => r['pourcent'],
            texte: (r) => r['etat'] == blocEtatAnnulee ? 'sans objet' : '${r['faites']}/${r['attendues']}',
            rendu: (_, r) {
              if (r['etat'] == blocEtatAnnulee) return const BadgeSigh('Sans objet');
              final manque = (r['manquantes'] as int) > 0;
              final complet = r['faites'] == r['attendues'];
              return BadgeSigh('${r['faites']}/${r['attendues']}${manque ? ' · ${r['manquantes']} manquante${r['manquantes'] == 1 ? '' : 's'}' : ''}',
                  ton: complet ? TonSigh.succes : (manque ? TonSigh.attention : TonSigh.neutre), icone: manque ? LucideIcons.triangleAlert : null);
            }),
      ],
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Avec une intervention : le dossier
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le dossier d'UNE intervention : en-tête, complétude, onglets pré, per et post. Posé en page (l'écran, avec [alChanger]) ou en tiroir (depuis le programme).
class DossierOperatoireVue extends StatelessWidget {
  const DossierOperatoireVue({super.key, required this.intervention, this.alChanger});
  final Fiche intervention;
  final VoidCallback? alChanger;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([for (final n in _collectionsDossier) m.collection(n)]),
        builder: (ctx, _) {
          final i = m.collection(colInterventionsBloc).parId(intervention['id']) ?? intervention;
          final etapes = parcoursDe(m, i);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Entete(c: c, i: i, etapes: etapes, alChanger: alChanger),
            const SizedBox(height: 12),
            _Forfait(c: c, i: i),
            const SizedBox(height: 16),
            OngletsSigh(onglets: [
              for (final (id, libelle) in [for (final p in blocPhasesParcours) (p.id, p.libelle)])
                OngletDef(
                    id: id,
                    libelle: libelle,
                    construire: (_) => _Phase(c: c, i: i, etapes: [for (final e in etapes) if (e.phase == id) e], phase: id)),
            ]),
          ]);
        });
  }
}

class _Entete extends StatelessWidget {
  const _Entete({required this.c, required this.i, required this.etapes, this.alChanger});
  final ContexteEcran c;
  final Fiche i;
  final List<EtapeParcoursBloc> etapes;
  final VoidCallback? alChanger;

  void _etat(BuildContext ctx, String vers) {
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

  /// TRACER UN IMPLANT (Spécification Hospitalisation & Bloc, 08/12/2026) : désignation, numéro de lot obligatoire (refus `LOT_IMPLANT_REQUIS`), quantité.
  void _implant(BuildContext ctx) {
    final ctl = ControleurFormulaire(const [
      ChampDef(nom: 'designation', libelle: 'Dispositif implanté', requis: true, col: ColChamp.plein),
      ChampDef(nom: 'lot', libelle: 'Numéro de lot', requis: true),
      ChampDef(nom: 'quantite', libelle: 'Quantité', type: TypeChamp.nombre),
    ], const {'quantite': 1});
    afficherModale<void>(ctx,
        titre: 'Tracer un implant',
        sousTitre: '${i['reference']} — ${i['patient']}',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('dossier:implant:ok'),
                  libelle: 'Enregistrer',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final refus = BlocProgrammationPoste.tracerImplant(c.magasin, i,
                        designation: '${v['designation'] ?? ''}', lot: '${v['lot'] ?? ''}', quantite: num.tryParse('${v['quantite'] ?? ''}') ?? 1);
                    if (refus != null) {
                      ToastsSigh.afficher(ctx, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste);
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Implant tracé.', type: TypeToast.succes, detail: '${v['designation']} — lot ${v['lot']}');
                  }),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = patientParCodeBloc(c.magasin, i['patientCode']);
    final age = p == null ? null : patAge(p, c.aujourdhui);
    final allergies = p == null ? const <String>[] : patListe(p['allergies']);
    final k = blocCompletudeParcours(etapes);
    final etat = '${i['etat']}';
    final equipe = [for (final e in blocEquipe(i)) '${blocPosteLibelle(e['poste'])} : ${e['nom']}'].join(' · ');
    final annulee = etat == blocEtatAnnulee;
    return CarteSigh(
        child: Column(key: const Key('dossier:entete'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${i['patient']}', style: const TextStyle(color: JetonsShell.slate900, fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w600)),
          Text([
            '${i['patientCode']}',
            if (age != null) '$age ans',
          ].join(' · '), style: const TextStyle(color: JetonsShell.slate600, fontSize: 14, height: 20 / 14)),
        ])),
        const SizedBox(width: 12),
        Wrap(spacing: 8, runSpacing: 4, children: [
          if (i['urgence'] == true) const BadgeSigh('Urgence', ton: TonSigh.danger, icone: LucideIcons.siren),
          BadgeSigh(blocEtatLibelle(etat), ton: _tonIntervention(etat)),
        ]),
      ]),
      const SizedBox(height: 8),
      if (allergies.isNotEmpty)
        Wrap(key: const Key('dossier:allergies'), spacing: 6, runSpacing: 4, children: [
          for (final a in allergies) BadgeSigh('Allergie : $a', ton: TonSigh.danger, icone: LucideIcons.triangleAlert),
        ])
      else if (p != null)
        const BadgeSigh('Aucune allergie renseignée', key: Key('dossier:sans-allergie')),
      const SizedBox(height: 12),
      DescListeSigh([
        ('Intervention', '${i['acte']} (${i['reference']})'),
        ('Salle', i['salle']),
        ('Date et heure', '${dateBloc(i['date'])} ${i['heure']} — ${i['dureeMinutes']} min'),
        ('Équipe', equipe.isEmpty ? null : equipe),
        if ('${i['motifAnnulation'] ?? ''}'.isNotEmpty) ('Motif d’annulation', i['motifAnnulation']),
        // Traçabilité des implants (Spécification Hospitalisation & Bloc, 08/12/2026) : numéro de lot obligatoire.
        if (blocImplants(i).isNotEmpty) ('Implants (lot)', [for (final x in blocImplants(i)) '${x['designation']} — lot ${x['lot']} × ${x['quantite'] ?? 1}'].join(' · ')),
      ]),
      const SizedBox(height: 12),
      if (!annulee)
        Row(key: const Key('dossier:completude'), children: [
          Expanded(
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: k.total == 0 ? 0 : k.faites / k.total, minHeight: 8, color: k.complet ? JetonsShell.success600 : JetonsShell.navy900, backgroundColor: JetonsShell.slate200))),
          const SizedBox(width: 12),
          Text('${k.faites} étape${k.faites > 1 ? 's' : ''} sur ${k.total} · ${k.pourcent} %', style: const TextStyle(fontSize: 13, color: JetonsShell.slate600)),
          const SizedBox(width: 8),
          if (k.manquantes > 0)
            BadgeSigh('${k.manquantes} manquante${k.manquantes > 1 ? 's' : ''}', key: const Key('dossier:manquantes'), ton: TonSigh.attention, icone: LucideIcons.triangleAlert)
          else if (k.complet)
            const BadgeSigh('Dossier complet', key: Key('dossier:complet'), ton: TonSigh.succes, icone: LucideIcons.circleCheck),
        ]),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (alChanger != null)
          BoutonSigh(key: const Key('dossier:changer'), libelle: 'Changer d’intervention', icone: LucideIcons.arrowLeftRight, variante: VarianteBouton.secondaire, onPressed: alChanger),
        if (c.droit.editer && etat == blocEtatProgrammee)
          BoutonSigh(key: const Key('dossier:demarrer'), libelle: 'Démarrer l’intervention', icone: LucideIcons.play, onPressed: () => _etat(context, blocEtatEnCours)),
        if (c.droit.editer && etat == blocEtatEnCours)
          BoutonSigh(key: const Key('dossier:terminer'), libelle: 'Terminer l’intervention', icone: LucideIcons.circleCheck, onPressed: () => _etat(context, blocEtatTerminee)),
        if (c.droit.editer && (etat == blocEtatEnCours || etat == blocEtatTerminee))
          BoutonSigh(
              key: const Key('dossier:implant'),
              libelle: 'Tracer un implant',
              icone: LucideIcons.tag,
              variante: VarianteBouton.secondaire,
              onPressed: () => _implant(context)),
      ]),
    ]));
  }
}

class _Phase extends StatelessWidget {
  const _Phase({required this.c, required this.i, required this.etapes, required this.phase});
  final ContexteEcran c;
  final Fiche i;
  final List<EtapeParcoursBloc> etapes;
  final String phase;

  @override
  Widget build(BuildContext context) {
    final k = blocCompletudeParcours(etapes);
    return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(key: Key('dossier:phase:$phase'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (i['etat'] != blocEtatAnnulee)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('${k.faites} étape${k.faites > 1 ? 's' : ''} sur ${k.total}', style: const TextStyle(fontSize: 13, color: JetonsShell.slate500))),
          for (final e in etapes) Padding(padding: const EdgeInsets.only(bottom: 12), child: _Etape(c: c, intervention: i, etape: e)),
        ]));
  }
}

class _Etape extends StatelessWidget {
  const _Etape({required this.c, required this.intervention, required this.etape});
  final ContexteEcran c;
  final Fiche intervention;
  final EtapeParcoursBloc etape;

  @override
  Widget build(BuildContext context) {
    final ouvrable = etape.ecran != 'm3-bloc-dossier' && (c.ouvre?.call(etape.ecran) ?? true);
    final f = etape.fiche;
    final consentement = etape.id == 'consentement';
    final acces = AccesSensible.de(c);
    final lisible = !consentement || (docCategoriesDesTypes[blocTypeDocumentConsentement] ?? docCategoriesParDefaut).every(acces.peut);
    final ref = f == null || etape.id == 'equipe' ? null : '${f['reference'] ?? f['id'] ?? ''} — ${dateBloc(f['date'] ?? f['dateHeure'] ?? f['dateOperation'] ?? f['signeLe'])}';
    return CarteSigh(
        key: Key('dossier:etape:${etape.id}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(etape.libelle, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: JetonsShell.slate900)),
              if (ref != null && ref.trim() != '—') Text(ref, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: JetonsShell.slate500)),
              if (etape.detail != null) Text(etape.detail!, style: const TextStyle(fontSize: 12, color: JetonsShell.slate600)),
            ])),
            const SizedBox(width: 8),
            BadgeSigh(blocEtapeEtatLibelle(etape.etat), key: Key('dossier:etat:${etape.id}'), ton: _tonEtat(etape.etat), icone: _iconeEtat(etape.etat)),
            if (!consentement && ouvrable && etape.etat != blocEtapeSansObjet) ...[
              const SizedBox(width: 8),
              BoutonSigh(
                  key: Key('dossier:ouvrir:${etape.id}'),
                  libelle: etape.faite ? 'Ouvrir' : 'Renseigner',
                  variante: VarianteBouton.secondaire,
                  taille: TailleBouton.sm,
                  onPressed: () => c.aller(etape.ecran)),
            ],
          ]),
          if (consentement) _Consentement(c: c, intervention: intervention, valable: f, lisible: lisible),
        ]));
  }
}

Widget _texteLu(Key cle, Fiche source) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Container(
        key: cle,
        constraints: const BoxConstraints(maxHeight: 240),
        decoration: BoxDecoration(border: Border.all(color: JetonsShell.slate200), borderRadius: BorderRadius.circular(8)),
        child: SingleChildScrollView(
            child: EditeurTexteRiche(
                valeur: '${source['texteRiche'] ?? ''}'.isNotEmpty ? '${source['texteRiche']}' : texteRicheDepuisTexte('${source['texte'] ?? ''}'),
                lectureSeule: true,
                hauteur: 220,
                libelle: 'Texte du consentement'))));

class _Consentement extends StatelessWidget {
  const _Consentement({required this.c, required this.intervention, required this.valable, required this.lisible});
  final ContexteEcran c;
  final Fiche intervention;
  final Fiche? valable;
  final bool lisible;

  void _signer(BuildContext ctx, Fiche texte) {
    final form = ControleurFormulaire([
      const ChampDef(nom: 'signataire', libelle: 'Nom de la personne qui signe', requis: true, col: ColChamp.plein),
      ChampDef(nom: 'qualite', libelle: 'Qualité', type: TypeChamp.select, requis: true, options: const [OptionChamp(blocQualitePatient, 'Le patient'), OptionChamp(blocQualiteRepresentant, 'Son représentant')]),
      const ChampDef(nom: 'lien', libelle: 'Lien avec le patient (représentant)', aide: 'Parent, tuteur, conjoint… obligatoire pour un représentant.'),
    ], {'signataire': '${intervention['patient']}', 'qualite': blocQualitePatient, 'lien': ''});
    afficherModale<void>(ctx,
        titre: 'Consentement éclairé',
        sousTitre: '${intervention['reference']} — ${intervention['patient']} — ${intervention['acte']}',
        taille: TailleModale.lg,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text('Texte lu (${texte['code']}, version ${texte['version']}, en vigueur depuis le ${dateBloc(texte['dateEffet'])}) :', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(height: 6),
          Container(
              key: const Key('consentement:texte'),
              constraints: const BoxConstraints(maxHeight: 220),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(border: Border.all(color: const Color(0xFFE2E8F0)), borderRadius: BorderRadius.circular(8)),
              child: SingleChildScrollView(child: EditeurTexteRiche(key: const Key('dossier:texte-consentement'), valeur: '${texte['texteRiche'] ?? ''}'.isNotEmpty ? '${texte['texteRiche']}' : texteRicheDepuisTexte('${texte['texte'] ?? ''}'), lectureSeule: true, hauteur: 260, libelle: 'Texte du consentement'))),
          const SizedBox(height: 12),
          FormulaireSigh(controleur: form),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('consentement:valider'),
                  libelle: 'Signer',
                  icone: LucideIcons.signature,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    final r = BlocProgrammationPoste.signer(c.magasin, intervention, role: c.role, signataire: '${v['signataire']}', qualite: '${v['qualite']}', lien: '${v['lien'] ?? ''}');
                    if (r.refus != null) {
                      ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Consentement signé.', type: TypeToast.succes, detail: '${r.fiche!['reference']} — empreinte ${docEmpreinteAbregee('${r.fiche!['empreinte']}')}');
                  }),
            ]);
  }

  Future<void> _revoquer(BuildContext ctx, Fiche cs) async {
    final motif = await confirmerAvecMotif(ctx,
        titre: 'Révoquer le consentement ?', message: 'Le patient retire son accord. La pièce est gardée avec son motif ; un nouveau consentement devra être signé.', libelleOk: 'Révoquer', dangereux: true, motifObligatoire: false);
    if (motif == null || !ctx.mounted) return;
    final refus = BlocProgrammationPoste.revoquer(c.magasin, cs, role: c.role, motif: motif);
    if (refus != null) {
      ToastsSigh.afficher(ctx, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste);
      return;
    }
    ToastsSigh.afficher(ctx, 'Consentement révoqué.', type: TypeToast.attention);
  }

  @override
  Widget build(BuildContext context) {
    final peut = gestePeutEcran(c, gesteBlocSignerConsentement);
    final cloture = intervention['etat'] == blocEtatTerminee || intervention['etat'] == blocEtatAnnulee;
    if (valable != null) {
      final v = valable!;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!lisible)
          NoteSigh(AccesSensible.de(c).mention(docCategoriesDesTypes[blocTypeDocumentConsentement]!.first), ton: TonSigh.attention)
        else
          DescListeSigh([
            ('Signé par', '${v['signataire']} (${v['qualite'] == blocQualiteRepresentant ? 'représentant : ${v['lien']}' : 'le patient'})'),
            ('Le', dateHeureBloc(v['signeLe'])),
            ('Texte', v['texteVersion']),
            ('Empreinte', docEmpreinteAbregee('${v['empreinte']}')),
            ('Enregistré par', v['enregistrePar']),
          ]),
        if (lisible && '${v['texte'] ?? ''}'.isNotEmpty) _texteLu(const Key('dossier:consentement-texte-signe'), v),
        if (peut && !cloture)
          Align(
              alignment: Alignment.centerLeft,
              child: BoutonSigh(key: const Key('consentement:revoquer'), libelle: 'Révoquer', variante: VarianteBouton.secondaire, taille: TailleBouton.sm, onPressed: () => _revoquer(context, v))),
      ]);
    }
    final texte = BlocProgrammationPoste.texteEnVigueur(c.magasin, intervention);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (texte == null)
        const NoteSigh('Aucun texte de consentement n’est en vigueur : le rédiger et le faire valider (écran « Programmation du bloc », onglet « Textes de consentement »).',
            key: Key('consentement:sans-texte'), ton: TonSigh.attention),
      if (texte != null && !blocTexteEstValide(texte))
        NoteSigh('Le texte en vigueur (${texte['code']}, version ${texte['version']}) est un brouillon : il doit être validé par le médecin responsable avant d’être signé (CONSENTEMENT_TEXTE_NON_VALIDE).',
            key: const Key('consentement:texte-non-valide'), ton: TonSigh.attention),
      if (texte != null && blocTexteEstValide(texte)) _texteLu(const Key('dossier:consentement-texte-en-vigueur'), texte),
      if (texte != null && blocTexteEstValide(texte) && peut && !cloture)
        Align(
            alignment: Alignment.centerLeft,
            child: Padding(padding: const EdgeInsets.only(top: 12), child: BoutonSigh(key: const Key('consentement:signer'), libelle: 'Faire signer le consentement', icone: LucideIcons.signature, taille: TailleBouton.sm, onPressed: () => _signer(context, texte)))),
      if (texte != null && blocTexteEstValide(texte) && !peut)
        const NoteSigh('Votre rôle ne détient pas le geste réservé « Faire signer le consentement éclairé d’une intervention ».', key: Key('consentement:sans-droit')),
    ]);
  }
}


/// LE FORFAIT OPÉRATOIRE AU PANIER DU SÉJOUR (Direction, 07/12/2026) : une intervention TERMINÉE porte son acte, son anesthésie et ses consommables au panier (facture de sortie du
/// séjour, ou du patient ambulatoire) ; ici, ce qui y est, ce qui est déjà facturé, et ce qui est écarté (forfait césarienne : jamais deux forfaits).
class _Forfait extends StatelessWidget {
  const _Forfait({required this.c, required this.i});
  final ContexteEcran c;
  final Fiche i;

  @override
  Widget build(BuildContext context) {
    if (i['etat'] != blocEtatTerminee) {
      return const NoteSigh('Le forfait opératoire entre au panier du séjour à la fin de l’intervention (état « Terminée »).', icone: LucideIcons.receipt);
    }
    final ecartees = <HosPrestationDoublon>[];
    final lignes = [
      for (final p in PrestationsSejourPoste.candidats(c.magasin, aujourdhui: c.aujourdhui, ecartees: ecartees))
        if (p['collection'] == colInterventionsBloc && '${p['id']}'.startsWith('${i['id']}#')) p
    ];
    final mien = [for (final e in ecartees) if ('${e.prestation['id']}'.startsWith('${i['id']}#')) e];
    final facturees = lignes.where((p) => '${p['factureId'] ?? ''}'.isNotEmpty).length;
    return NoteSigh(
        '${'${i['admissionId'] ?? ''}'.isNotEmpty ? 'Au panier du séjour' : 'À facturer au patient (ambulatoire)'} : ${lignes.length} ligne(s) (acte, anesthésie, consommables), dont $facturees déjà facturée(s).'
        '${mien.isEmpty ? '' : ' ${mien.map((e) => e.motif).join(' ')}'}',
        key: const Key('dossier:forfait'),
        ton: mien.isEmpty ? TonSigh.info : TonSigh.attention,
        icone: LucideIcons.receipt);
  }
}
