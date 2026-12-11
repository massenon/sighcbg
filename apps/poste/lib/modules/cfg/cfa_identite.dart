import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/identite_poste.dart';
import '../../core/service_parametres.dart';
import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../core/service_installation.dart';
import '../../impression/apercu.dart' show ImpressionPoste;
import '../../impression/entete_papier.dart';
import '../../impression/pdf.dart' show PolicesPdf, pdfTestPapier;
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart' show gestePeutEcran;
import 'cfa_commun.dart';
import 'cfb_commun.dart';
import 'cfb_fiscal.dart' show idRegimeTva, libelleRegimeTva;
import '../mecef/commun.dart' show paramFiscal;
import '../mecef/gestes_fiscaux.dart' show previsualiserTicket;
import 'cfb_configuration_fiscale.dart';

/// `cfg-entetes` : « Papier à en-tête officiel », l'en-tête RÉSULTANT : la version de l'identité légale EN FORCE À LA DATE DU JOUR (lue au magasin,
/// `identiteLegale`, jamais la constante) et son état de validation. Il n'écrit rien : l'identité se corrige à « Identité & papier à en-tête » et à
/// « Paramètres fiscaux », se valide, et chaque pièce imprimée la reprend à SA date (E2277).
class EcranEntetes extends StatefulWidget with EcranMaquette {
  const EcranEntetes({super.key});
  @override
  String get titre => 'Papier à en-tête officiel';
  @override
  String get description => 'L’unique identité légale imprimée sur tous les états de la clinique.';
  @override
  String get regle =>
      'Tous les états portent le même en-tête : celui de la version de l’identité légale en force à la date de la pièce. L’identité se corrige en un seul endroit (Identité & papier à en-tête, Paramètres fiscaux), se valide, et chaque pièce imprimée la reprend. Une mention laissée vide n’est pas imprimée.';

  @override
  State<EcranEntetes> createState() => _EtatEntetes();
}

class _EtatEntetes extends State<EcranEntetes> {
  bool _amorce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_amorce) return;
    _amorce = true;
    ConfigurationFiscalePoste.amorcer(ContexteEcran.of(context).magasin);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final cf = ConfigurationFiscalePoste(c);
    return ListenableBuilder(
        listenable: cf.versions,
        builder: (context, _) {
          final f = cf.identiteEnForce();
          final b = cf.identiteImprimee();
          final futures = cfbNoteVersionsAVenir(cf);
          return cfaPile([
            cfbBandeauEtat(cf, identite: true, libelle: 'identité légale'),
            if (futures != null) futures,
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'IFU imprimé', valeur: b.ifu.isEmpty ? '0' : '1', icone: LucideIcons.hash, ton: b.ifu.isEmpty ? TonSigh.attention : TonSigh.succes, indice: b.ifu.isEmpty ? null : b.ifu),
              KpiSigh(libelle: 'RCCM imprimé', valeur: b.rccm.isEmpty ? '0' : '1', icone: LucideIcons.scale, ton: b.rccm.isEmpty ? TonSigh.attention : TonSigh.succes, indice: b.rccm.isEmpty ? null : b.rccm),
              KpiSigh(
                  libelle: 'Version en force',
                  valeur: 'v${b.version ?? 1}',
                  icone: LucideIcons.history,
                  ton: TonSigh.navy,
                  indice: b.debut != null ? 'depuis le ${dateFR(DateTime.parse(isoJour(b.debut)))}' : 'depuis l’ouverture du dossier'),
              const KpiSigh(libelle: 'États alimentés', valeur: 'Tous', icone: LucideIcons.printer, ton: TonSigh.navy),
            ]),
            CarteSigh(
                titre: 'Identité légale imprimée sur chaque état',
                child: DescListeSigh([
                  ('Dénomination', '${b.nom}${b.forme.isNotEmpty ? ' : ${b.forme}' : ''}'),
                  ('Mention d’activité', b.activite.isEmpty ? cfaMentionARenseigner : b.activite),
                  ('Forme juridique', b.forme.isEmpty ? cfaMentionARenseigner : b.forme),
                  ('Devise de l’établissement', b.slogan.isEmpty ? cfaMentionARenseigner : b.slogan),
                  ('Adresse', '${b.adresse} · ${b.bp}'),
                  ('Téléphones', b.telephones.join(' / ')),
                  ('Ligne rendez-vous', b.telephoneRdv.isEmpty ? '—' : b.telephoneRdv),
                  ('Courriel', b.email),
                  ('IFU', b.ifu.isEmpty ? cfaMentionARenseigner : b.ifu),
                  ('RCCM', b.rccm.isEmpty ? cfaMentionARenseigner : b.rccm),
                  ('N° employeur CNSS', numeroCnssIdentite(c.magasin, c.aujourdhui).isEmpty ? cfaMentionARenseigner : numeroCnssIdentite(c.magasin, c.aujourdhui)),
                  ('Autorisation d’ouverture', b.autorisationOuverture.isEmpty ? cfaMentionARenseigner : b.autorisationOuverture),
                  ('Formule de politesse des factures', b.formulePolitesse.isEmpty ? cfaMentionARenseigner : b.formulePolitesse),
                  ('Autorisation d’exercice', b.autorisationExercice ?? 'Non imprimée : ${b.autorisationExerciceMotif}'),
                  ('Régime de TVA affiché', b.regimeTva.isEmpty ? cfaMentionARenseigner : _libelleRegime(c, b.regimeTva)),
                  ('Régime d’imposition', b.regimeImposition.isEmpty ? cfaMentionARenseigner : (regimesImpositionSemence.where((r) => r.id == b.regimeImposition).firstOrNull?.libelle ?? b.regimeImposition)),
                  // K4 (Direction, 09/12/2026) : « Validé par <nom> (<rôle>) le JJ/MM/AAAA ».
                  ('Validation', f?['valideLe'] != null ? mentionValideePar(nom: f!['validePar'], role: f['valideRole'], le: f['valideLe']) : 'À valider (écran Paramètres fiscaux)'),
                ])),
            Wrap(spacing: 8, runSpacing: 8, children: [
              BoutonSigh(libelle: 'Paramètres fiscaux et validation', icone: LucideIcons.landmark, variante: VarianteBouton.secondaire, taille: TailleBouton.sm, onPressed: () => c.aller('cfg-fiscalite')),
              BoutonSigh(libelle: 'Identité & papier à en-tête', icone: LucideIcons.image, variante: VarianteBouton.secondaire, taille: TailleBouton.sm, onPressed: () => c.aller('cfg-branding')),
            ]),
            const NoteSigh(cfaNoteAnciennesPieces, icone: LucideIcons.archive),
            // LE PAPIER PAR FORMAT (Configuration v2, 07/12/2026) : marges, en-tête, pied et filigrane de chaque format, lus par l'impression ; test d'impression PDF par format.
            const CartePapierFormats(),
          ]);
        });
  }
}

/// La carte « Formats de papier » : pour chaque format (A4 portrait, A4 paysage, A5, ticket 80 mm), le réglage EN VIGUEUR (paramètre daté `impression.papier.<format>`), la commande
/// « Régler » (nouvelle version datée ; ABSENTE sans le droit de régler, ou sur un poste rattaché) et le « Test d'impression » (un PDF du format, « Enregistrer sous »).
class CartePapierFormats extends StatelessWidget {
  const CartePapierFormats({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: c.magasin.collection(parCollectionParametres),
        builder: (ctx, _) {
          final service = serviceParametres(c.magasin, auteur: () => acteur(c).nom);
          final jour = parametreDateIso(c.aujourdhui);
          final peutRegler = c.droit.editer && !ServiceInstallation.de(c.magasin).rattache;
          final lignes = [
            for (final f in formatsPapier.entries)
              () {
                final r = lireReglagePapier(f.key, service.valeur(clePapier(f.key), jour));
                return <String, Object?>{
                  'id': f.key,
                  'format': f.value,
                  'marges': 'H ${r.margeHaut} · B ${r.margeBas} · G ${r.margeGauche} · D ${r.margeDroite} mm',
                  'entete': r.entete ? 'Oui' : 'Non',
                  'pied': r.pied ? 'Oui' : 'Non',
                  'filigrane': r.filigrane.trim().isEmpty ? 'Aucun' : r.filigrane.trim(),
                };
              }()
          ];
          return CarteSigh(
              key: const Key('cfa:papier-formats'),
              titre: 'Formats de papier',
              child: cfaPile([
                const NoteSigh(
                    'Chaque format a ses marges, son en-tête, son pied et son filigrane : un réglage ajoute une version datée, les pièces déjà imprimées ne changent pas. Les valeurs d’origine sont celles du moteur d’impression, à valider par la Direction.',
                    icone: LucideIcons.ruler),
                MiniTableauSigh(colonnes: [
                  ColonneMini('Format', (x) => '${x['format']}'),
                  ColonneMini('Marges', (x) => '${x['marges']}'),
                  ColonneMini('En-tête', (x) => '${x['entete']}'),
                  ColonneMini('Pied', (x) => '${x['pied']}'),
                  ColonneMini('Filigrane', (x) => '${x['filigrane']}'),
                ], lignes: lignes),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final f in formatsPapier.entries) ...[
                    if (peutRegler)
                      BoutonSigh(
                          key: Key('papier:regler:${f.key}'),
                          libelle: 'Régler ${f.value}',
                          icone: LucideIcons.slidersHorizontal,
                          variante: VarianteBouton.secondaire,
                          taille: TailleBouton.sm,
                          onPressed: () => _reglerPapier(ctx, c, f.key)),
                    BoutonSigh(
                        key: Key('papier:test:${f.key}'),
                        libelle: 'Test ${f.value}',
                        icone: LucideIcons.printer,
                        variante: VarianteBouton.secondaire,
                        taille: TailleBouton.sm,
                        onPressed: () => testerPapier(ctx, c, f.key)),
                  ],
                ]),
              ], espace: 12));
        });
  }
}

/// Le TEST D'IMPRESSION d'un format : le PDF d'une page du format réglé (identité en vigueur), par « Enregistrer sous ». Annuler n'écrit rien et le dit.
Future<void> testerPapier(BuildContext ctx, ContexteEcran c, String format) async {
  try {
    final p = await PolicesPdf.charger();
    final octets = await pdfTestPapier(format, p,
        identite: ConfigurationFiscalePoste(c).identiteImprimee(),
        reglage: lireReglagePapier(format, serviceParametres(c.magasin, auteur: () => 'lecture').valeur(clePapier(format), parametreDateIso(c.aujourdhui))));
    final chemin = await ImpressionPoste.telecharger(octets, 'test-impression-$format');
    if (!ctx.mounted) return;
    ToastsSigh.afficher(ctx, chemin == null ? 'Test annulé : aucun fichier n’a été écrit.' : 'Test d’impression enregistré.',
        type: chemin == null ? TypeToast.info : TypeToast.succes, detail: chemin);
  } catch (e) {
    if (ctx.mounted) ToastsSigh.afficher(ctx, 'Test d’impression impossible.', type: TypeToast.erreur, detail: '$e');
  }
}

/// Régler un format : une NOUVELLE VERSION DATÉE du paramètre (jamais une réécriture).
void _reglerPapier(BuildContext ctx, ContexteEcran c, String format) {
  final service = serviceParametres(c.magasin, auteur: () => acteur(c).nom);
  final r = lireReglagePapier(format, service.valeur(clePapier(format), parametreDateIso(c.aujourdhui)));
  String nb(double v) => v == v.truncateToDouble() ? '${v.toInt()}' : '$v';
  final ctl = ControleurFormulaire([
    const ChampDef(nom: 'haut', libelle: 'Marge haute (mm)', type: TypeChamp.nombre, requis: true, col: ColChamp.demi),
    const ChampDef(nom: 'bas', libelle: 'Marge basse (mm)', type: TypeChamp.nombre, requis: true, col: ColChamp.demi),
    const ChampDef(nom: 'gauche', libelle: 'Marge gauche (mm)', type: TypeChamp.nombre, requis: true, col: ColChamp.demi),
    const ChampDef(nom: 'droite', libelle: 'Marge droite (mm)', type: TypeChamp.nombre, requis: true, col: ColChamp.demi),
    const ChampDef(nom: 'entete', libelle: 'Imprimer l’en-tête', type: TypeChamp.case_, col: ColChamp.demi),
    const ChampDef(nom: 'pied', libelle: 'Imprimer le pied', type: TypeChamp.case_, col: ColChamp.demi),
    const ChampDef(nom: 'filigrane', libelle: 'Filigrane (vide : aucun)', col: ColChamp.plein),
    const ChampDef(nom: 'dateEffet', libelle: 'Effectif à partir du', type: TypeChamp.date, requis: true, col: ColChamp.demi),
    const ChampDef(nom: 'motif', libelle: 'Motif', col: ColChamp.plein),
  ], {
    'haut': nb(r.margeHaut),
    'bas': nb(r.margeBas),
    'gauche': nb(r.margeGauche),
    'droite': nb(r.margeDroite),
    'entete': r.entete,
    'pied': r.pied,
    'filigrane': r.filigrane,
    'dateEffet': parametreDateIso(c.aujourdhui),
  });
  afficherModale<void>(ctx,
      titre: 'Papier — ${formatsPapier[format]}',
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('papier:enregistrer'),
                libelle: 'Enregistrer',
                icone: LucideIcons.save,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  double? mm(Object? x) {
                    final d = double.tryParse('${x ?? ''}'.replaceAll(',', '.').trim());
                    return d == null || d < margePapierMin || d > margePapierMax ? null : d;
                  }

                  final marges = [mm(v['haut']), mm(v['bas']), mm(v['gauche']), mm(v['droite'])];
                  if (marges.contains(null)) {
                    ToastsSigh.afficher(ctx, 'Chaque marge est un nombre de millimètres entre ${nb(margePapierMin)} et ${nb(margePapierMax)}.', type: TypeToast.erreur);
                    return;
                  }
                  final nouveau = ReglagePapier(
                      margeHaut: marges[0]!,
                      margeBas: marges[1]!,
                      margeGauche: marges[2]!,
                      margeDroite: marges[3]!,
                      entete: v['entete'] == true,
                      pied: v['pied'] == true,
                      filigrane: '${v['filigrane'] ?? ''}'.replaceAll(';', ',').trim());
                  final res = service.regler(clePapier(format), texteReglagePapier(nouveau), '${v['dateEffet']}',
                      motif: '${v['motif'] ?? ''}', detientGeste: (g) => gestePeutEcran(c, g));
                  if (!res.ok) {
                    ToastsSigh.afficher(ctx, res.refus!.motif, type: TypeToast.erreur, detail: res.refus!.geste);
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, 'Réglage du format ${formatsPapier[format]} enregistré (version ${res.valeur!.version}).', type: TypeToast.succes);
                }),
          ]);
}

/// `cfg-branding` : « Identité & papier à en-tête ». CFG-BRANDING ÉCRIT VRAIMENT (E2270 corrigé dans la maquette, porté ici : E2277). « Enregistrer » ne
/// faisait que journaliser et annoncer ; l'identité vit désormais dans la collection `identiteLegale`, par versions datées, et cet écran en écrit la part
/// VISIBLE (dénomination, sigle, slogan, logo, adresse, pays, téléphones, courriel). Les mentions FISCALES (forme, IFU, RCCM, autorisation, adresse fiscale,
/// devise, TVA) se saisissent et se VALIDENT à « Paramètres fiscaux » : c'est la MÊME fiche, chaque écran ses champs. Les options d'impression sont des
/// RÉGLAGES d'exploitation (`impression.filigrane`) lus par l'impression ; la case « pied de page normalisé » est retirée : le
/// pied est obligatoire (RG-12).
class EcranBranding extends StatefulWidget with EcranMaquette {
  const EcranBranding({super.key});
  @override
  String get titre => 'Identité & papier à en-tête';
  @override
  String get description => 'Paramétrage de l’identité visuelle et des coordonnées reprises sur tous les documents édités.';
  @override
  String get regle =>
      'Ces paramètres alimentent automatiquement tous les états imprimables : facture, ordonnance, bulletin de paie, bon de sortie, état comptable. Aucune mention légale n’est saisie document par document. L’identité est une donnée de référence datée : après validation, toute modification crée une version avec sa date d’effet.';

  @override
  State<EcranBranding> createState() => _EtatBranding();
}

class _EtatBranding extends State<EcranBranding> {
  bool _amorce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_amorce) return;
    _amorce = true;
    ConfigurationFiscalePoste.amorcer(ContexteEcran.of(context).magasin);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final cf = ConfigurationFiscalePoste(c);
    return ListenableBuilder(
        listenable: Listenable.merge([cf.versions, c.magasin.collection('reglages')]),
        builder: (context, _) {
          final futures = cfbNoteVersionsAVenir(cf);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cfaLectureSeule(c),
            cfbBandeauEtat(cf, identite: true, libelle: 'identité légale'),
            if (futures != null) ...[const SizedBox(height: 16), futures],
            const SizedBox(height: 16),
            LayoutBuilder(builder: (ctx, k) {
              final deux = k.maxWidth >= 1024;
              final gauche = cfaPile([
                _CarteIdentite(key: ValueKey('identite:${cf.identiteImprimee().version}'), cf: cf),
                const NoteSigh(
                    'Les mentions fiscales (forme juridique, IFU, RCCM, autorisation d’ouverture, adresse fiscale, devise, régime de TVA) se saisissent et se valident à l’écran Paramètres fiscaux : c’est la même fiche, chaque écran y écrit ses champs.',
                    icone: LucideIcons.landmark),
                Align(
                    alignment: Alignment.centerLeft,
                    child: BoutonSigh(
                        libelle: 'Paramètres fiscaux (IFU / RCCM) et validation',
                        icone: LucideIcons.arrowRight,
                        variante: VarianteBouton.secondaire,
                        taille: TailleBouton.sm,
                        onPressed: () => c.aller('cfg-fiscalite'))),
              ]);
              final droite = cfaPile([
                _CarteApercu(cf: cf),
                const _CarteRessources(),
                const NoteSigh('Les états produits reprennent la version de l’identité en force à la date de la pièce.', ton: TonSigh.succes, icone: LucideIcons.circleCheck)
              ]);
              if (!deux) return cfaPile([gauche, droite]);
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: gauche), const SizedBox(width: 16), Expanded(child: droite)]);
            }),
          ]);
        });
  }
}

/// Les champs que `cfg-branding` écrit (`CHAMPS_BRANDING`).
/// Configuration v2 (07/12/2026) : + la mention d'activité (`activite`, « Services Médicaux »…) et la boîte postale (`bp`, la même que « Paramètres fiscaux »).
const List<String> champsBranding = ['nom', 'nomCourt', 'sigle', 'activite', 'slogan', 'formulePolitesse', 'logo', 'adresse', 'bp', 'pays', 'telephones', 'telephoneRdv', 'email', 'ifuDate'];

/// LE NUMÉRO D'EMPLOYEUR CNSS (Direction, 06/12/2026 : « champ de l'identité de chaque clinique ») se saisit sur cet écran ; il se GARDE dans le paramètre daté
/// `paie.numeroEmployeurCnss` (une seule source, celle que lisent les bulletins et les états CNSS), réglé sous le geste « Régler les paramètres de la clinique ».
const String cleNumeroEmployeurCnss = 'paie.numeroEmployeurCnss';

/// Le numéro d'employeur CNSS en vigueur (vide tant qu'il n'est pas saisi : jamais un numéro supposé).
String numeroCnssIdentite(Magasin m, DateTime jour) {
  try {
    return '${serviceParametres(m, auteur: () => 'lecture').valeur(cleNumeroEmployeurCnss, parametreDateIso(jour)) ?? ''}'.trim();
  } catch (_) {
    return '';
  }
}

class _CarteIdentite extends StatefulWidget {
  const _CarteIdentite({super.key, required this.cf});
  final ConfigurationFiscalePoste cf;
  @override
  State<_CarteIdentite> createState() => _CarteIdentiteState();
}

class _CarteIdentiteState extends State<_CarteIdentite> {
  late final IdentiteImprimee _i = widget.cf.identiteImprimee();
  late final ControleurFormulaire _ctl = ControleurFormulaire([
    const ChampDef.section('Dénomination'),
    const ChampDef(nom: 'nom', libelle: 'Dénomination sociale', requis: true, col: ColChamp.plein),
    const ChampDef(nom: 'nomCourt', libelle: 'Nom court (en-tête des pièces)', requis: true),
    const ChampDef(nom: 'sigle', libelle: 'Sigle', requis: true),
    const ChampDef(
        nom: 'activite',
        libelle: 'Mention d’activité (sous la dénomination)',
        col: ColChamp.plein,
        aide: 'Par exemple « Services Médicaux » : imprimée sous la dénomination, sur le papier à en-tête et le ticket. Vide : rien n’est imprimé.'),
    const ChampDef(nom: 'logo', libelle: 'Logo (chemin de la ressource)', aide: 'Un chemin de ressource, pas un fichier : le fichier se dépose dans « Ressources graphiques ».'),
    const ChampDef(nom: 'slogan', libelle: 'Devise ou slogan', col: ColChamp.plein),
    const ChampDef(nom: 'formulePolitesse', libelle: 'Formule de politesse (bas des factures)', col: ColChamp.plein, aide: 'Vide : aucune formule n’est imprimée.'),
    const ChampDef.section('Coordonnées'),
    const ChampDef(nom: 'adresse', libelle: 'Adresse géographique', col: ColChamp.plein),
    const ChampDef(nom: 'bp', libelle: 'Boîte postale (BP)', aide: 'La même mention qu’à « Paramètres fiscaux » : la modifier ici la modifie là.'),
    const ChampDef(nom: 'pays', libelle: 'Pays'),
    const ChampDef(nom: 'email', libelle: 'Adresse électronique', type: TypeChamp.email),
    const ChampDef(nom: 'telephones', libelle: 'Téléphones (séparés par « / »)', requis: true),
    const ChampDef(nom: 'telephoneRdv', libelle: 'Ligne rendez-vous'),
    const ChampDef(nom: 'ifuDate', libelle: 'Date de l’IFU (imprimée après le numéro)'),
    const ChampDef(
        nom: 'numeroEmployeurCnss',
        libelle: 'Numéro d’employeur CNSS',
        aide: 'Obligatoire pour éditer les bulletins et les états CNSS. Vide : les pièces de paie disent « à renseigner » (aucun numéro supposé).'),
    const ChampDef.section('Options d’impression (réglages d’exploitation, lus par le moteur d’impression)'),
    const ChampDef(nom: 'filigrane', libelle: 'Filigrane par défaut', type: TypeChamp.select, options: [OptionChamp('', ''), OptionChamp('Document officiel'), OptionChamp('Confidentiel')]),
  ], {
    'nom': _i.nom,
    'nomCourt': _i.nomCourt,
    'sigle': _i.sigle,
    'activite': _i.activite,
    'bp': _i.bp,
    'numeroEmployeurCnss': numeroCnssIdentite(widget.cf.m, widget.cf.maintenant),
    'logo': _i.logo,
    'slogan': _i.slogan,
    'formulePolitesse': _i.formulePolitesse,
    'adresse': _i.adresse,
    'pays': _i.pays,
    'email': _i.email,
    'telephones': _i.telephones.join(' / '),
    'telephoneRdv': _i.telephoneRdv,
    'ifuDate': _i.ifuDate,
    'filigrane': '${cfbReglage(widget.cf.m, 'impression.filigrane', '') ?? ''}',
  });

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _enregistrer(BuildContext context) {
    final v = _ctl.valider();
    if (v == null) {
      ToastsSigh.afficher(context, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
      return;
    }
    final cf = widget.cf;
    // Les options d'impression ne sont pas des champs de l'identité : des réglages, lus par l'impression. Un fileul ne les écrit pas non plus (garde du magasin).
    if (cfbRefuseSiGarde(context, () {
      cfbPoserReglage(cf.m, 'impression.filigrane', '${v['filigrane'] ?? ''}');
    })) return;
    // Le numéro d'employeur CNSS : une NOUVELLE VERSION DATÉE du paramètre, seulement s'il a changé ; refus nommé sans le geste réservé.
    final cnss = '${v['numeroEmployeurCnss'] ?? ''}'.trim();
    final c = ContexteEcran.of(context);
    if (cnss != numeroCnssIdentite(cf.m, c.aujourdhui)) {
      final r = serviceParametres(cf.m, auteur: () => acteur(c).nom)
          .regler(cleNumeroEmployeurCnss, cnss, parametreDateIso(c.aujourdhui), motif: 'Saisi à « Identité & papier à en-tête »', detientGeste: (g) => gestePeutEcran(c, g));
      if (!r.ok) {
        ToastsSigh.afficher(context, r.refus!.motif, type: TypeToast.erreur, detail: r.refus!.geste);
        return;
      }
    }
    cfbEnregistrerIdentiteDepuis(context, cf, 'cfg-branding', {for (final k in champsBranding) k: v[k]});
  }

  void _previsualiser(BuildContext context) {
    final j = widget.cf.identiteImprimee();
    cfaImprimer(context,
        titre: 'Aperçu du papier à en-tête',
        sousTitre: 'Modèle appliqué à tous les documents édités',
        blocs: [
          const BlocTexte(
              'Ce document illustre le gabarit officiel appliqué automatiquement à l’ensemble des états produits par le système : factures normalisées, ordonnances, bulletins de paie, bons de commande et de sortie, résultats de laboratoire, états comptables et rapports de direction.'),
          BlocTableau(TableauEtat(colonnes: [
            ColonneEtat(libelle: 'Mention', valeur: (l) => l['k']),
            ColonneEtat(libelle: 'Valeur', valeur: (l) => l['v']),
          ], lignes: [
            // Une mention vide n'a pas de ligne : l'aperçu montre ce que la pièce imprimera, rien de plus.
            for (final l in [
              {'k': 'Dénomination', 'v': j.nom},
              {'k': 'Mention d’activité', 'v': j.activite},
              {'k': 'Forme juridique', 'v': j.forme},
              {'k': 'Adresse postale', 'v': j.bp},
              {'k': 'Téléphones', 'v': j.telephones.join(' / ')},
              {'k': 'Adresse électronique', 'v': j.email},
              {'k': 'Autorisation d’ouverture', 'v': j.autorisationOuverture},
              {'k': 'IFU', 'v': j.ifu},
              {'k': 'Date de l’IFU', 'v': j.ifuDate},
              {'k': 'RCCM', 'v': j.rccm},
              {'k': 'N° employeur CNSS', 'v': numeroCnssIdentite(widget.cf.m, widget.cf.maintenant)},
            ])
              if ('${l['v']}'.isNotEmpty) l,
          ])),
        ],
        signatures: const [Signature('La Direction', qualite: PaiQualite.daf)]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return CarteSigh(
        titre: 'Paramètres de l’identité (part visible)',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormulaireSigh(controleur: _ctl),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            // Écrire l'identité est une écriture : la commande est ABSENTE sans le droit (la prévisualisation reste ouverte).
            if (c.droit.editer) BoutonSigh(key: const Key('cfa:branding:enregistrer'), libelle: 'Enregistrer', icone: LucideIcons.save, onPressed: () => _enregistrer(context)),
            BoutonSigh(libelle: 'Prévisualiser un état', icone: LucideIcons.eye, variante: VarianteBouton.secondaire, onPressed: () => _previsualiser(context)),
            // L'aperçu du ticket 80 mm (Configuration v2, 07/12/2026) : le MÊME que celui de la configuration MECeF (identité et imprimante de caisse en vigueur, lignes fictives).
            BoutonSigh(
                key: const Key('cfa:branding:ticket'),
                libelle: 'Aperçu du ticket 80 mm',
                icone: LucideIcons.receiptText,
                variante: VarianteBouton.secondaire,
                onPressed: () => previsualiserTicket(context)),
          ]),
        ]));
  }
}

class _CarteApercu extends StatelessWidget {
  const _CarteApercu({required this.cf});
  final ConfigurationFiscalePoste cf;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(valueListenable: versionIdentite, builder: (ctx, _, __) => _construire(ctx));

  Widget _construire(BuildContext context) {
    final c = ContexteEcran.of(context);
    final i = cf.identiteImprimee();
    return CarteSigh(
        titre: 'Aperçu du papier à en-tête (version ${i.version ?? 1} en force)',
        child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: JetonsShell.slate300)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // Le MÊME en-tête que la feuille A4 et le PDF (P0-13) : trois zones, double filet, aucune ligne vide.
              EnteteLegal(identite: i, echelle: 0.9),
              const SizedBox(height: 16),
              const Text('(corps du document)', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic, color: JetonsShell.slate400)),
              const SizedBox(height: 16),
              Container(
                  padding: const EdgeInsets.only(top: 8),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: JetonsShell.slate300))),
                  child: Text('${EnteteTroisZones.depuis(i).piedLegal} · Document généré par ${acteur(c).nom} le ${dateHeure(c.aujourdhui)} · Réf. ${i.sigle}-XXXXXXXX-0001 · ${EnteteTroisZones.depuis(i).editeDepuis}',
                      style: const TextStyle(fontSize: 8, color: JetonsShell.slate500))),
            ])));
  }
}

class _CarteRessources extends StatelessWidget {
  const _CarteRessources();

  static Widget _vignette(Fiche? f, String nom, bool fourni) {
    final donnees = f == null ? null : f['donnees'];
    if (fourni && donnees is String && donnees.startsWith('data:') && donnees.contains(',')) {
      try {
        return ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.memory(base64Decode(donnees.substring(donnees.indexOf(',') + 1)), width: 36, height: 36, fit: BoxFit.cover, semanticLabel: nom, errorBuilder: (_, __, ___) => const SizedBox(width: 36, height: 36)));
      } catch (_) {/* une donnée illisible n'empêche pas d'afficher la ligne */}
    }
    return Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: fourni ? JetonsShell.success50 : JetonsShell.slate100, borderRadius: BorderRadius.circular(8)),
        child: Icon(fourni ? LucideIcons.image : LucideIcons.imageOff, size: 16, color: fourni ? JetonsShell.success600 : JetonsShell.slate400));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('ressources');
    return ListenableBuilder(
        listenable: col,
        builder: (ctx, _) {
          // La fiche de l'identité enregistrée vit dans la même collection (diffusée par la mère) : ce n'est pas une ressource graphique.
          final deposees = [for (final x in col.actives) if (x['type'] != 'identite') x];
          final attendues = {for (final r in cfaRessourcesAttendues) r.$1};
          final lignes = <Widget>[];
          for (final r in cfaRessourcesAttendues) {
            lignes.add(_ligne(ctx, c, col, r.$1, r.$2, r.$3, [for (final x in deposees) if (x['type'] == r.$1) x]));
          }
          for (final x in deposees) {
            if (!attendues.contains(x['type'])) lignes.add(_ligne(ctx, c, col, '${x['type']}', '${x['libelle']}', 'Ressource ajoutée par la clinique', [x]));
          }
          return CarteSigh(
              titre: 'Ressources graphiques',
              actions: [
                if (c.droit.editer) BoutonSigh(libelle: 'Déposer une ressource', icone: LucideIcons.upload, taille: TailleBouton.sm, onPressed: () => _deposer(context, c, col, null, null)),
              ],
              child: cfaPile(lignes, espace: 8));
        });
  }

  Widget _ligne(BuildContext ctx, ContexteEcran c, CollectionMagasin col, String type, String nom, String usage, List<Fiche> fichiers) {
    final fourni = fichiers.isNotEmpty;
    final f = fourni ? fichiers.first : null;
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: JetonsShell.slate200)),
        child: Row(children: [
          _vignette(f, nom, fourni),
          const SizedBox(width: 12),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nom, style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: JetonsShell.slate800)),
            Text(fourni ? '${f!['fichier']} · ${cfaPoids(cfaNombre(f['taille']))} · déposé le ${cfaVrai(f['_creeLe']) ? dateFR(DateTime.parse('${f['_creeLe']}').toLocal()) : '—'}' : usage,
                overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate400)),
          ])),
          if (fourni) ...[
            if (fichiers.length > 1) BadgeSigh('${fichiers.length} fichiers', ton: TonSigh.info),
            const SizedBox(width: 4),
            const BadgeSigh('Déposé', ton: TonSigh.succes),
            if (c.droit.editer) BoutonIcone(icone: LucideIcons.replace, libelle: 'Remplacer', onPressed: () => _deposer(ctx, c, col, type, f)),
            if (c.droit.annuler) BoutonIcone(icone: LucideIcons.trash2, libelle: 'Retirer', onPressed: () => _retirer(ctx, col, f!)),
          ] else ...[
            const BadgeSigh('À fournir', ton: TonSigh.attention),
            if (c.droit.editer) BoutonIcone(icone: LucideIcons.upload, libelle: 'Déposer', onPressed: () => _deposer(ctx, c, col, type, null)),
          ],
        ]));
  }

  Future<void> _retirer(BuildContext ctx, CollectionMagasin col, Fiche f) async {
    final ok = await confirmerSigh(ctx,
        titre: 'Retirer « ${f['libelle']} » ?',
        message:
            'La ressource est archivée, non supprimée : elle reste restaurable depuis la corbeille. Les états édités après ce retrait ne la reprendront plus.',
        libelleOk: 'Retirer',
        dangereux: true);
    if (!ok || !ctx.mounted) return;
    final annuler = col.archiver(f['id']);
    ToastsSigh.afficher(ctx, 'Ressource retirée.', type: TypeToast.succes, annuler: annuler);
  }

  static const _extensions = {'png': 'image/png', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'webp': 'image/webp', 'svg': 'image/svg+xml'};

  /// Le dépôt : le fichier image est lu sur le poste et CONSERVÉ avec les données (aucune requête réseau). Le sélecteur de fichier natif n'est pas encore
  /// branché (écart E847) : le chemin du fichier se saisit.
  void _deposer(BuildContext ctx, ContexteEcran c, CollectionMagasin col, String? type, Fiche? remplace) {
    final attendue = cfaRessourcesAttendues.where((r) => r.$1 == type).firstOrNull;
    final ctl = ControleurFormulaire([
      const ChampDef(nom: 'libelle', libelle: 'Intitulé', requis: true, col: ColChamp.plein),
      ChampDef(nom: 'type', libelle: 'Emploi', type: TypeChamp.select, requis: true, options: [for (final r in cfaRessourcesAttendues) OptionChamp(r.$1, r.$2), const OptionChamp('autre', 'Autre usage')]),
      const ChampDef(nom: 'usage', libelle: 'Où elle apparaît', col: ColChamp.plein),
      const ChampDef(
          nom: 'chemin',
          libelle: 'Fichier image',
          requis: true,
          col: ColChamp.plein,
          indicatif: '/chemin/vers/le/fichier.png',
          aide: 'PNG, JPEG, WebP ou SVG. Le chemin du fichier sur ce poste.'),
    ], {'libelle': attendue?.$2 ?? '', 'type': type ?? 'autre', 'usage': attendue?.$3 ?? ''});
    afficherModale<void>(ctx,
        titre: remplace != null ? 'Remplacer la ressource' : 'Déposer une ressource graphique',
        sousTitre: attendue?.$2,
        taille: TailleModale.md,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormulaireSigh(controleur: ctl),
          const SizedBox(height: 12),
          const NoteSigh('Le fichier est conservé dans le poste, avec le reste des données : aucune requête réseau, conformément à la contrainte hors ligne de la clinique.'),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: remplace != null ? 'Remplacer' : 'Déposer',
                  icone: LucideIcons.upload,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final chemin = '${v['chemin']}'.trim();
                    final ext = chemin.contains('.') ? chemin.split('.').last.toLowerCase() : '';
                    final fichier = File(chemin);
                    // Refus nommés : un fichier qui n'existe pas, ou qui n'est pas une image, ne devient jamais une ressource.
                    if (!_extensions.containsKey(ext)) {
                      ToastsSigh.afficher(ctx, 'Choisir un fichier image (PNG, JPEG, WebP ou SVG).', type: TypeToast.attention);
                      return;
                    }
                    if (!fichier.existsSync()) {
                      ToastsSigh.afficher(ctx, 'Fichier introuvable : $chemin', type: TypeToast.attention);
                      return;
                    }
                    final octets = fichier.readAsBytesSync();
                    final fiche = <String, Object?>{
                      'libelle': v['libelle'],
                      'type': v['type'],
                      'usage': v['usage'],
                      'donnees': 'data:${_extensions[ext]};base64,${base64Encode(octets)}',
                      'fichier': chemin.split(RegExp(r'[\\/]')).last,
                      'taille': octets.length,
                    };
                    if (remplace != null) col.archiver(remplace['id']);
                    col.inserer({'statut': 'actif', ...fiche, '_creePar': acteur(c).nom, '_creeLe': c.aujourdhui.toIso8601String()}, prefixe: 'RES');
                    fermer();
                    ToastsSigh.afficher(ctx, 'Ressource « ${v['libelle']} » enregistrée.', type: TypeToast.succes, detail: 'Elle alimentera les états imprimables.');
                  }),
            ]);
  }
}

/// Le régime de TVA enregistré, en toutes lettres : l'identifiant du référentiel fiscal devient son libellé ; un ancien texte libre reste tel quel.
String _libelleRegime(ContexteEcran c, String valeur) {
  final regimes = paramFiscal(c.magasin).regimes;
  final id = idRegimeTva(valeur, regimes);
  return id.isEmpty ? valeur : libelleRegimeTva(regimes.firstWhere((r) => r.id == id));
}
