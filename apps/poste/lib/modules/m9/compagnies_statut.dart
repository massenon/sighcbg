import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/gestes_magasin.dart';
import '../../donnees/magasin.dart';
import '../../donnees/ventilation_assureur_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'commun.dart';

/// LE STATUT CONTRACTUEL d'une compagnie, dans sa fiche (spécification « Compagnies partenaires », 08/12/2026) : statut, motif, demande en cours et ses validations, taux de rejet moyen ;
/// les commandes (surveillance, suspension, réactivation, résiliation, validation, abandon) sont ABSENTES sans le geste de la Direction ou de la Comptabilité. Aucune règle ici
/// (`ass_partenaires.dart`).
Widget carteStatutCompagnie(ContexteEcran c, Fiche a0) {
  final col = c.magasin.collection('assureurs');
  return ListenableBuilder(
      listenable: Listenable.merge([col, c.magasin.collection('facturesMere')]),
      builder: (ctx, _) {
        final a = col.parId(a0['id']) ?? a0;
        final statut = assStatutContrat(a);
        final demande = assDemandeStatut(a);
        final g = gestesDuMagasin(c.magasin);
        final habilite = g.peut(c.role, gesteValiderRefDirection) || g.peut(c.role, gesteCorrigerFactureTiers);
        final taux = assRecouvrement(meres: actives(c, 'facturesMere'), factures: actives(c, 'factures'), compagnie: '${a['code']}').parCompagnie.firstOrNull?.taux;
        void geste(String quoi, {String vers = ''}) {
          final besoinMotif = quoi != 'valider';
          final ctl = ControleurFormulaire([
            if (besoinMotif) const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, requis: true, col: ColChamp.plein),
          ], const {});
          afficherModale<void>(ctx,
              titre: switch (quoi) {
                'valider' => 'Valider : ${assLibelleStatutContrat(demande?['vers'])}',
                'abandonner' => 'Abandonner la demande',
                _ => '${assLibelleStatutContrat(vers)} — ${a['nom']}',
              },
              sousTitre: quoi == 'demander' && assChangementDoubleValidation(statut, vers)
                  ? 'Double validation : la Direction et la Comptabilité, deux personnes distinctes. Votre demande vaut première validation ; rien ne change avant la seconde.'
                  : (quoi == 'valider' ? 'Seconde validation : le statut s’applique aujourd’hui.' : null),
              corps: besoinMotif ? FormulaireSigh(controleur: ctl) : const Text('Le changement est journalisé.'),
              pied: (fermer) => [
                    BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
                    BoutonSigh(
                        key: Key('compagnie:statut:$quoi'),
                        libelle: 'Confirmer',
                        icone: LucideIcons.check,
                        onPressed: () {
                          final v = besoinMotif ? ctl.valider() : const <String, Object?>{};
                          if (v == null) return;
                          final r = statutCompagnie(c.magasin, '${a['id']}', quoi, vers: vers, motif: '${v['motif'] ?? ''}', role: c.role, maintenant: c.aujourdhui, auteur: acteur(c).nom);
                          if (!r.ok) {
                            ToastsSigh.afficher(ctx, 'Refusé (${r.refus!.code}).', type: TypeToast.erreur, detail: '${r.refus!.motif} ${r.refus!.geste}', duree: const Duration(seconds: 12));
                            return;
                          }
                          fermer();
                          ToastsSigh.afficher(ctx, 'Statut : ${assLibelleStatutContrat(assStatutContrat(r.fiche))}${assDemandeStatut(r.fiche!) == null ? '' : ' (demande en attente de seconde validation)'}.',
                              type: TypeToast.succes, annuler: r.annuler);
                        }),
                  ]);
        }

        return CarteSigh(
            key: const Key('compagnie:statut'),
            titre: 'Statut contractuel et tiers payant',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DescListeSigh([
                ('Statut', BadgeSigh(assLibelleStatutContrat(statut), ton: switch (statut) { 'actif' => TonSigh.succes, 'surveillance' => TonSigh.attention, 'suspendu' => TonSigh.danger, _ => TonSigh.neutre })),
                if ('${a['statutContratLe'] ?? ''}'.isNotEmpty) ('Depuis', '${dateDe(a['statutContratLe'])}${'${a['statutContratMotif'] ?? ''}'.isEmpty ? '' : ' — ${a['statutContratMotif']}'}'),
                ('Taux de rejet moyen', taux == null ? 'Non calculable' : pourcent(taux)),
                if (demande != null)
                  ('Demande en cours',
                      '${assLibelleStatutContrat(demande['vers'])} — ${demande['motif']} ; ${[for (final x in (demande['validations'] as List? ?? const [])) '${(x as Map)['qualite'] == assQualiteDirection ? 'Direction' : 'Comptabilité'} : ${x['par']}'].join(', ')}'),
              ]),
              if (statut == 'suspendu' || statut == 'resilie') ...[
                const SizedBox(height: 8),
                Text('${statut == 'suspendu' ? motifTiersPayantSuspendu : motifTiersPayantResilie} (${statut == 'suspendu' ? codeTiersPayantSuspendu : codeTiersPayantResilie}) : accueil, caisse et pharmacie.',
                    style: const TextStyle(color: JetonsShell.danger600, fontSize: 12, fontWeight: FontWeight.w600)),
              ],
              if (habilite) ...[
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (demande != null) ...[
                    BoutonSigh(libelle: 'Valider la demande', icone: LucideIcons.badgeCheck, taille: TailleBouton.sm, onPressed: () => geste('valider')),
                    BoutonSigh(libelle: 'Abandonner la demande', icone: LucideIcons.x, variante: VarianteBouton.secondaire, taille: TailleBouton.sm, onPressed: () => geste('abandonner')),
                  ] else if (statut != 'resilie') ...[
                    if (statut == 'actif') BoutonSigh(libelle: 'Mettre sous surveillance', icone: LucideIcons.eye, variante: VarianteBouton.secondaire, taille: TailleBouton.sm, onPressed: () => geste('demander', vers: 'surveillance')),
                    if (statut == 'actif' || statut == 'surveillance')
                      BoutonSigh(key: const Key('compagnie:suspendre'), libelle: 'Suspendre le tiers payant', icone: LucideIcons.pause, variante: VarianteBouton.secondaire, taille: TailleBouton.sm, onPressed: () => geste('demander', vers: 'suspendu')),
                    if (statut != 'actif') BoutonSigh(libelle: 'Réactiver', icone: LucideIcons.play, variante: VarianteBouton.secondaire, taille: TailleBouton.sm, onPressed: () => geste('demander', vers: 'actif')),
                    BoutonSigh(libelle: 'Résilier la convention', icone: LucideIcons.archive, variante: VarianteBouton.secondaire, taille: TailleBouton.sm, onPressed: () => geste('demander', vers: 'resilie')),
                  ],
                ]),
              ],
            ]));
      });
}
