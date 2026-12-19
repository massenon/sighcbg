import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/service_parametres.dart' show seuilClinique;
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'rha_commun.dart';
import 'rhb_commun.dart';

/// Briques communes aux compléments RH du 06/12/2026 (écrans hybrides, départ, contrats, congés, badges signés) : mise en page et lecture du magasin seulement. Les règles sont dans
/// `packages/domaine/lib/src/rh/rh_v2_regles.dart`.

/// Un refus se nomme : le motif, puis le geste de correction et le code.
void rheRefus(BuildContext ctx, RefusRh2 r) => ToastsSigh.afficher(ctx, r.motif, type: TypeToast.erreur, detail: '${r.geste} (${r.code})');

/// Le refus d'une fonction de l'assurance du personnel (M10), affiché de la même façon.
void rheRefusM10(BuildContext ctx, RefusM10 r) => ToastsSigh.afficher(ctx, r.motif, type: TypeToast.erreur, detail: '${r.geste} (${r.code})');

String rheAuteur(ContexteEcran c) => acteur(c).nom;
String rheInstant(ContexteEcran c) => c.aujourdhui.toIso8601String();
String rheAujourdhui(ContexteEcran c) => iso(c.aujourdhui);

/// Le nom complet d'un agent par son identifiant (archivé compris : un dossier se conserve) ; « — » s'il est inconnu.
String rheNomAgent(Magasin m, Object? id) => '${m.collection('personnel').parId(id)?['nomComplet'] ?? '—'}';

Fiche? rheAgent(Magasin m, Object? id) => m.collection('personnel').parId(id);

/// La date « JJ/MM/AAAA » d'un jour ISO ; « — » si vide.
String rheDate(Object? v) {
  final j = rh2Jour(v);
  if (j.isEmpty) return '—';
  final p = j.split('-');
  return '${p[2]}/${p[1]}/${p[0]}';
}

/// Le badge d'un choix de référentiel (libellé et ton).
Widget rheBadge(List<Rh2Choix> l, Object? id) => BadgeSigh(rh2Libelle(l, id), ton: rhbTon(rh2Ton(l, id)));

List<OptionChamp> rheOptions(List<Rh2Choix> l) => [for (final x in l) OptionChamp(x.id, x.label)];

List<OptionChamp> rheOptionsAgents(Magasin m) => rhaOptionsEmployes(m);

/// LA MODALE DE SAISIE des compléments RH : le formulaire, puis [enregistrer] qui rend le REFUS nommé (la modale reste ouverte, le refus s'affiche) ou `null` (elle se ferme).
void rheSaisir(BuildContext ctx,
    {required String titre,
    String? sousTitre,
    required List<ChampDef> champs,
    Map<String, Object?> initial = const {},
    String libelle = 'Enregistrer',
    IconData icone = LucideIcons.save,
    String? note,
    Key? cle,
    TailleModale taille = TailleModale.md,
    required RefusRh2? Function(Map<String, Object?> saisie) enregistrer,
    String? succes}) {
  final ctl = ControleurFormulaire(champs, {...initial});
  afficherModale<void>(ctx,
      titre: titre,
      sousTitre: sousTitre,
      taille: taille,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (note != null) ...[NoteSigh(note), const SizedBox(height: 12)],
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: cle,
                libelle: libelle,
                icone: icone,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final r = enregistrer(v);
                  if (r != null) return rheRefus(ctx, r);
                  fermer();
                  if (succes != null) ToastsSigh.afficher(ctx, succes, type: TypeToast.succes);
                }),
          ]);
}

/// Archiver une fiche avec son motif journalisé (RG-14 : « supprimer » = archiver ; RG-12 : le motif se garde).
Future<void> rheArchiver(BuildContext ctx, ContexteEcran c, String collection, Fiche f, {required String entite, required String reference}) async {
  final motif = await confirmerAvecMotif(ctx, titre: 'Archiver', message: 'Archiver « $reference » ? La fiche est conservée et reste consultable aux archives.', libelleOk: 'Archiver');
  if (motif == null) return;
  final annuler = c.magasin.collection(collection).archiver(f['id']);
  c.magasin.journaliser('Motif d’archivage', 'M10', entite, reference, null, {'motif': motif});
  if (ctx.mounted) ToastsSigh.afficher(ctx, 'Fiche archivée.', type: TypeToast.succes, annuler: annuler);
}

/// Une colonne de texte simple.
ColonneTableau rheCol(String cle, String libelle, String Function(Fiche) texte, {bool droite = false, bool mono = false}) => ColonneTableau(
    cle: cle,
    libelle: libelle,
    droite: droite,
    sansCoupure: mono,
    texte: texte,
    rendu: (_, f) => Text(texte(f), style: mono ? const TextStyle(fontFamily: 'LiberationMono', fontSize: 12) : null));

/// « à renseigner » : ce qui n'a pas de valeur se DIT, il ne se lit jamais comme zéro.
const String rheARenseigner = 'à renseigner';

/// Un nombre de jours ou d'heures sans décimale inutile (« 12 », « 2,5 »).
String rheNombre(num? v) => v == null ? rheARenseigner : (v == v.roundToDouble() ? nombre(v) : nombre(v, 1));

/// Les deux horizons d'échéance des contrats EN VIGUEUR aujourd'hui (paramètres datés `rh.contratEcheanceProcheJours` et `rh.contratEcheanceJours`) : le proche, puis le long.
List<int> rheHorizonsContrat(ContexteEcran c) => [seuilClinique(c.magasin, rh2CleEcheanceProche, c.aujourdhui), seuilClinique(c.magasin, rh2CleEcheance, c.aujourdhui)];

/// La référence suivante d'une série du référentiel de numérotation (préfixe et largeur réglables, jamais écrits ici).
String rheReference(ContexteEcran c, String serie, Iterable<Fiche> existants) => numeroSuivant(serie, date: c.aujourdhui, existants: existants);
