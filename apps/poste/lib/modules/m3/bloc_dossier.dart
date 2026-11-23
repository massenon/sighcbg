import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/bloc_programmation_poste.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'bloc_commun.dart';

/// `m3-bloc-dossier` — « Dossier opératoire » (Direction, 23/11/2026) : tout ce qui entoure UNE intervention, avant (consentement, consultation pré-anesthésique), pendant (check-listes, compte rendu
/// d'anesthésie) et après (compte rendu opératoire). Le dossier LIT les fiches des écrans existants : rien n'est copié. Le CONSENTEMENT ÉLECTRONIQUE se signe ici : le texte en vigueur (en base, versionné
/// par date) est lu, puis signé par le patient ou son représentant (nom, date, empreinte). Une étape manquante est SIGNALÉE, jamais bloquante : l'urgence vitale n'attend pas une fiche.
///
/// Le type de document « Consentement éclairé » est celui de la gestion documentaire : la lecture du consentement exige les mêmes catégories sensibles que lui.
class EcranBlocDossier extends StatefulWidget with EcranMaquette {
  const EcranBlocDossier({super.key});

  @override
  String get titre => 'Dossier opératoire';

  @override
  String get description => 'Pré, per et post-opératoire d’une intervention : consentement signé, CPA, check-listes, comptes rendus.';

  @override
  String get regle =>
      'Le dossier lit les fiches des écrans existants, il ne les copie pas. Une étape manquante est signalée, jamais bloquante. Le texte du consentement vient de la base (version en vigueur à la date du jour) ; la signature du patient ou de son représentant porte son nom, la date et l’empreinte du texte lu. Faire signer relève d’un geste réservé réglable.';

  @override
  State<EcranBlocDossier> createState() => _EcranBlocDossierState();
}

class _EcranBlocDossierState extends State<EcranBlocDossier> {
  String? _id;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([for (final n in [colInterventionsBloc, colConsentementsBloc]) m.collection(n)]),
        builder: (ctx, _) {
          final l = trierPar([for (final i in BlocProgrammationPoste.interventions(m)) if (i['etat'] != blocEtatAnnulee) i], (i) => '${i['date']} ${i['heure']}').reversed.toList();
          if (_id == null && l.isNotEmpty) _id = '${l.first['id']}';
          final choisie = l.where((i) => '${i['id']}' == _id).firstOrNull;
          final form = ControleurFormulaire([
            ChampDef(
                nom: 'intervention',
                libelle: 'Intervention',
                type: TypeChamp.select,
                col: ColChamp.plein,
                sansPreselection: true,
                options: [for (final i in l) OptionChamp('${i['id']}', '${i['reference']} — ${i['date']} ${i['heure']} — ${i['patient']} — ${i['acte']}')]),
          ], {'intervention': _id ?? ''});
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (l.isEmpty)
              const NoteSigh('Aucune intervention programmée : programmer l’intervention à l’écran « Programmation du bloc ».')
            else ...[
              ListenableBuilder(
                  listenable: form,
                  builder: (_, __) {
                    final v = '${form['intervention'] ?? ''}';
                    if (v.isNotEmpty && v != _id) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _id = v) : null);
                    return FormulaireSigh(controleur: form);
                  }),
              const SizedBox(height: 12),
              if (choisie != null) DossierOperatoireVue(intervention: choisie),
            ],
          ]);
        });
  }
}

/// Le dossier d'UNE intervention : en-tête, consentement, étapes pré, per et post. Posé en page (l'écran) ou en tiroir (depuis le programme).
class DossierOperatoireVue extends StatelessWidget {
  const DossierOperatoireVue({super.key, required this.intervention});
  final Fiche intervention;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([for (final n in [colInterventionsBloc, colConsentementsBloc, colTextesConsentementBloc, 'cpa', 'checklistsBloc', 'crAnesthesie', 'crOperatoires']) m.collection(n)]),
        builder: (ctx, _) {
          final i = m.collection(colInterventionsBloc).parId(intervention['id']) ?? intervention;
          final etapes = blocDossierOperatoire(i,
              consentements: m.collection(colConsentementsBloc).actives,
              cpa: m.collection('cpa').actives,
              checklists: m.collection('checklistsBloc').actives,
              cra: m.collection('crAnesthesie').actives,
              cro: m.collection('crOperatoires').actives);
          final manquantes = blocEtapesManquantes(etapes);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DescListeSigh([
              ('Référence', i['reference']),
              ('État', blocEtatLibelle(i['etat'])),
              ('Patient', '${i['patient']} (${i['patientCode']})'),
              ('Acte', i['acte']),
              ('Salle', i['salle']),
              ('Date et heure', '${dateBloc(i['date'])} ${i['heure']} — ${i['dureeMinutes']} min'),
              ('Urgence', i['urgence'] == true ? 'Oui' : 'Non'),
              ('Équipe', [for (final e in blocEquipe(i)) '${blocPosteLibelle(e['poste'])} : ${e['nom']}'].join(' · ')),
              if ('${i['motifAnnulation'] ?? ''}'.isNotEmpty) ('Motif d’annulation', i['motifAnnulation']),
            ]),
            const SizedBox(height: 12),
            if (manquantes.isNotEmpty)
              NoteSigh('Signalé : ${manquantes.map((e) => e.libelle.toLowerCase()).join(', ')} — non trouvé(s) au dossier. Rien n’est bloqué : l’urgence n’attend pas une fiche.',
                  key: const Key('dossier:manquantes'), ton: TonSigh.attention, icone: LucideIcons.triangleAlert)
            else
              const NoteSigh('Dossier complet : toutes les étapes sont au dossier.', key: Key('dossier:complet'), ton: TonSigh.succes, icone: LucideIcons.circleCheck),
            for (final (phase, titre) in const [('pre', 'Avant l’intervention'), ('per', 'Pendant l’intervention'), ('post', 'Après l’intervention')])
              sectionBloc(titre, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final e in etapes.where((e) => e.phase == phase)) _Etape(c: c, intervention: i, etape: e),
              ])),
          ]);
        });
  }
}

class _Etape extends StatelessWidget {
  const _Etape({required this.c, required this.intervention, required this.etape});
  final ContexteEcran c;
  final Fiche intervention;
  final EtapeDossierBloc etape;

  @override
  Widget build(BuildContext context) {
    final ouvrable = etape.ecran != 'm3-bloc-dossier' && (c.ouvre?.call(etape.ecran) ?? true);
    final f = etape.fiche;
    final consentement = etape.id == 'consentement';
    final acces = AccesSensible.de(c);
    final lisible = !consentement || (docCategoriesDesTypes[blocTypeDocumentConsentement] ?? docCategoriesParDefaut).every(acces.peut);
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(etape.libelle, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
            BadgeSigh(etape.faite ? 'Au dossier' : 'Manquant', ton: etape.faite ? TonSigh.succes : TonSigh.attention, icone: etape.faite ? LucideIcons.check : LucideIcons.triangleAlert),
            if (!consentement && ouvrable) ...[
              const SizedBox(width: 8),
              BoutonSigh(
                  key: Key('dossier:ouvrir:${etape.id}'),
                  libelle: etape.faite ? 'Ouvrir' : 'Renseigner',
                  variante: VarianteBouton.secondaire,
                  taille: TailleBouton.sm,
                  onPressed: () => c.aller(etape.ecran)),
            ],
          ]),
          if (f != null && !consentement)
            Text('${f['reference'] ?? f['id']} — ${dateBloc(f['date'] ?? f['dateHeure'] ?? f['dateOperation'])}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          if (consentement) _Consentement(c: c, intervention: intervention, valable: f, lisible: lisible),
        ]));
  }
}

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
      if (texte != null && blocTexteEstValide(texte) && peut && !cloture)
        Align(
            alignment: Alignment.centerLeft,
            child: BoutonSigh(key: const Key('consentement:signer'), libelle: 'Faire signer le consentement', icone: LucideIcons.signature, taille: TailleBouton.sm, onPressed: () => _signer(context, texte))),
      if (texte != null && blocTexteEstValide(texte) && !peut)
        const NoteSigh('Votre rôle ne détient pas le geste réservé « Faire signer le consentement éclairé d’une intervention ».', key: Key('consentement:sans-droit')),
    ]);
  }
}
