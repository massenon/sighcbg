import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/service_installation.dart';
import '../../core/service_parametres.dart';
import '../../donnees/magasin.dart';
import '../../donnees/session_caisse_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../../sync/service_validations_deposees.dart';
import 'commun.dart';

/// `m8-parametres-caisse` — « Paramètres de caisse » (Direction de Baguidi, réponses du 23/11/2026, nuit) : le compte du coffre, le fond de caisse fixe, la réserve de liquidité, le seuil de
/// remise exceptionnelle et les coupures du franc CFA. Écran RÉSERVÉ au geste `caisse_parametres` (administrateur et DAF d'origine, réglable à la fiche de rôle) : sans lui, l'écran ne
/// s'ouvre pas ; une commande interdite est absente.
///
/// Les MONTANTS sont des paramètres datés (une nouvelle version à partir d'une date d'effet, jamais une réécriture) : la mère écrit, un poste rattaché dépose et la mère applique sous le rôle de
/// l'auteur. Les COUPURES sont un référentiel en base (créer, modifier, archiver, restaurer).
class EcranParametresCaisse extends StatelessWidget with EcranMaquette {
  const EcranParametresCaisse({super.key});

  @override
  String get titre => 'Paramètres de caisse';

  @override
  String get description => 'Compte du coffre, fond de caisse fixe, coupures du franc CFA, réserve de liquidité, seuil de remise exceptionnelle.';

  @override
  String get regle =>
      'Ces valeurs ne sont écrites dans aucune règle : elles se lisent ici, en base, avec un défaut, et se versionnent par date. Le seuil de remise est une PROPOSITION de 10 % de la pièce, jamais arrêtée : la Direction la valide ou la remplace. Le compte du coffre est vide tant que le comptable ne l’a pas arrêté : l’alimentation de caisse est alors refusée en le disant. Les coupures du franc CFA sont des valeurs d’attente, à confirmer par la Direction.';

  static const _cles = [
    cleCaisseCompteCoffre,
    cleCaisseFondFixe,
    cleCaisseReserveLiquidite,
    cleCaisseSeuilRemisePct,
    cleCaissePlusieursSessionsParGuichet,
    cleCaisseCompteCreditPatient,
    cleCaisseCompteAttenteEcart,
    cleCaisseCompteEcartManquant,
    cleCaisseCompteEcartExcedent,
    cleCaisseCompteProduitAvoir,
  ];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mg = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([mg.collection(parCollectionParametres), mg.collection(parCollectionUsages), mg.collection(colCoupuresCaisse), mg.collection('comptes')]),
        builder: (ctx, _) {
          final peut = gestesEcran(c).peut(c.role, gesteCaisseParametres);
          if (!peut) {
            final r = refusParametresCaisse(gestesEcran(c), c.role)!;
            return NoteSigh('${r.code} : ${r.motif}', key: const Key('parametres-caisse:refus'), ton: TonSigh.attention, icone: LucideIcons.lock);
          }
          final service = serviceParametres(mg, auteur: () => acteurNom(c), horloge: () => c.aujourdhui);
          final affiches = {for (final p in service.parFamille(parametreDateIso(c.aujourdhui))['caisse'] ?? const <ParametreAffiche>[]) p.definition.cle: p};
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const NoteSigh(
                'Valeurs d’attente et propositions : le seuil de remise (10 %) est une PROPOSITION à valider par la Direction ; le compte du coffre, le fond fixe et la réserve de liquidité ne sont pas arrêtés ; les coupures du franc CFA sont à confirmer. Rien n’est présenté comme arrêté tant qu’une décision ne l’a pas posé.',
                key: Key('parametres-caisse:note'),
                ton: TonSigh.info,
                icone: LucideIcons.info),
            const SizedBox(height: 16),
            for (final cle in _cles)
              if (affiches[cle] != null) ...[_CarteParametre(c: c, p: affiches[cle]!), const SizedBox(height: 12)],
            const SizedBox(height: 4),
            _Coupures(c: c),
          ]);
        });
  }
}

/// Les paramètres dont la valeur est un NUMÉRO DE COMPTE du plan comptable (graine « à valider » par le comptable).
const Set<String> _clesComptes = {cleCaisseCompteCreditPatient, cleCaisseCompteAttenteEcart, cleCaisseCompteEcartManquant, cleCaisseCompteEcartExcedent, cleCaisseCompteProduitAvoir};

String _valeur(DefinitionParametre d, Object? v) {
  if (d.type == TypeParametre.booleen) return v == true ? 'Oui' : 'Non';
  if (_clesComptes.contains(d.cle)) return 'Compte $v';
  if (d.cle == cleCaisseCompteCoffre) return '$v'.isEmpty ? 'Non réglé (alimentation refusée)' : '$v';
  if (d.cle == cleCaisseSeuilRemisePct) return '${v is num && v == v.roundToDouble() ? v.round() : v} % de la pièce';
  return v is num ? money(v) : '$v';
}

class _CarteParametre extends StatelessWidget {
  const _CarteParametre({required this.c, required this.p});
  final ContexteEcran c;
  final ParametreAffiche p;

  DefinitionParametre get d => p.definition;

  /// Le statut dit à l'écran : une valeur jamais réglée est un défaut d'attente ; le seuil est une PROPOSITION.
  String get _statut {
    if (p.origine == 'defaut') return d.cle == cleCaisseSeuilRemisePct ? 'Proposition à valider (jamais arrêtée)' : 'Valeur d’attente (à valider)';
    return 'Version ${p.version}, effective depuis le ${_dateFr(p.dateEffet ?? '')}';
  }

  @override
  Widget build(BuildContext context) {
    return CarteSigh(
        key: Key('parametres-caisse:carte:${d.cle}'),
        titre: d.libelle,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Valeur en vigueur aujourd’hui', _valeur(d, p.valeur)),
            ('Statut', _statut),
            ('Prochaine version', p.prochaine == null ? 'Aucune' : '${_valeur(d, p.prochaine!.valeur)} à partir du ${_dateFr(p.prochaine!.dateEffet!)}'),
          ]),
          const SizedBox(height: 6),
          Text(d.aide, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 8),
          Align(
              alignment: Alignment.centerLeft,
              child: BoutonSigh(key: Key('parametres-caisse:regler:${d.cle}'), libelle: 'Régler à partir d’une date', icone: LucideIcons.slidersHorizontal, taille: TailleBouton.sm, onPressed: () => _regler(context))),
        ]));
  }

  void _regler(BuildContext ctx) {
    final mg = c.magasin;
    final estCompte = d.cle == cleCaisseCompteCoffre;
    final estNumeroCompte = _clesComptes.contains(d.cle);
    final estBool = d.type == TypeParametre.booleen;
    final plan = mg.collection('comptes').actives;
    final comptes = comptesTresorerieDuPlan(plan).where((x) => x.num != compteCaisse).toList();
    final ctl = ControleurFormulaire([
      if (estCompte)
        ChampDef(
            nom: 'valeur',
            libelle: 'Compte du coffre (classe 5 du plan comptable)',
            type: TypeChamp.select,
            col: ColChamp.plein,
            sansPreselection: true,
            indicatif: 'Aucun (alimentation refusée)',
            options: [for (final x in comptes) OptionChamp(x.num, '${x.num} — ${x.libelle}')],
            aide: 'À arrêter par le comptable. Jamais le compte de la caisse ($compteCaisse).')
      else if (estBool)
        const ChampDef(nom: 'valeur', libelle: 'Valeur', type: TypeChamp.select, requis: true, options: [OptionChamp('non', 'Non'), OptionChamp('oui', 'Oui')])
      else if (estNumeroCompte)
        const ChampDef(nom: 'valeur', libelle: 'Numéro de compte du plan comptable', requis: true, aide: 'À arrêter par le comptable : la valeur d’attente est une graine « à valider ».')
      else
        ChampDef(nom: 'valeur', libelle: d.cle == cleCaisseSeuilRemisePct ? 'Nouveau seuil (% du brut de la pièce, de 0 à 100)' : 'Nouvelle valeur (FCFA)', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'dateEffet', libelle: 'Effective à partir du', type: TypeChamp.date, requis: true, aide: 'Les pièces émises à cette date ou après l’utiliseront.'),
      const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ], {'valeur': estBool ? (p.valeur == true ? 'oui' : 'non') : '${p.valeur}', 'dateEffet': parametreDateIso(c.aujourdhui)});
    afficherModale<void>(ctx,
        titre: 'Régler : ${d.libelle}',
        sousTitre: 'Valeur actuelle : ${_valeur(d, p.valeur)}',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('parametres-caisse:enregistrer'),
                  libelle: 'Enregistrer',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    final Object valeur;
                    if (estCompte) {
                      valeur = '${v['valeur'] ?? ''}'.trim();
                      final refus = refusCompteCoffre('$valeur', plan);
                      if (refus != null) {
                        ToastsSigh.afficher(ctx, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 10));
                        return;
                      }
                    } else if (estBool) {
                      valeur = '${v['valeur']}' == 'oui';
                    } else if (estNumeroCompte) {
                      valeur = '${v['valeur'] ?? ''}'.trim();
                      if ('$valeur'.isEmpty) {
                        ToastsSigh.afficher(ctx, 'Le numéro de compte est vide.', type: TypeToast.erreur);
                        return;
                      }
                    } else {
                      final n = num.tryParse('${v['valeur']}'.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));
                      if (n == null) {
                        ToastsSigh.afficher(ctx, 'La valeur saisie n’est pas un nombre.', type: TypeToast.erreur);
                        return;
                      }
                      valeur = d.type == TypeParametre.entier ? n.toInt() : n;
                    }
                    final g = ServiceValidationsDeposees.de(mg).reglerSousGeste(d.cle, valeur, '${v['dateEffet']}',
                        role: c.role, acteur: acteurNom(c), estMere: !ServiceInstallation.de(mg).rattache, motif: '${v['motif'] ?? ''}', gestes: droitsGestesEcran(c));
                    if (g.refus != null) {
                      ToastsSigh.afficher(ctx, '${g.refus!.code} : ${g.refus!.motif}', type: TypeToast.erreur, detail: g.refus!.geste, duree: const Duration(seconds: 10));
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, g.version != null ? 'Nouvelle version enregistrée.' : 'Réglage transmis à la mère, en attente de confirmation.',
                        type: g.version != null ? TypeToast.succes : TypeToast.info,
                        detail: g.version != null ? 'Version ${g.version!.version}, effective à partir du ${_dateFr('${v['dateEffet']}')}.' : 'La mère l’applique sous votre rôle ; la valeur actuelle s’applique d’ici là.');
                  }),
            ]);
  }
}

String _dateFr(String iso) {
  final p = iso.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LES COUPURES
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _Coupures extends StatelessWidget {
  const _Coupures({required this.c});
  final ContexteEcran c;

  void _refus(BuildContext ctx, RefusSession r) => ToastsSigh.afficher(ctx, '${r.code} : ${r.motif}', type: TypeToast.erreur, detail: r.geste, duree: const Duration(seconds: 10));

  @override
  Widget build(BuildContext context) {
    final mg = c.magasin;
    final lignes = coupuresPourEcran(mg.collection(colCoupuresCaisse).toutes);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Expanded(child: Text('Coupures du franc CFA', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
        BoutonSigh(key: const Key('coupures:nouvelle'), libelle: 'Nouvelle coupure', icone: LucideIcons.plus, onPressed: () => _formulaire(context, null)),
      ]),
      const SizedBox(height: 8),
      TableauSigh(
        titre: 'Coupures (billets et pièces) proposées au billetage',
        lignes: lignes,
        taillePage: 20,
        triInitial: 'valeur',
        sensInitial: 'desc',
        nomExport: 'coupures-de-caisse',
        messageVide: 'Aucune coupure.',
        selectionnable: false,
        actionsLigne: (context, f) => [
          if (f['statut'] == 'archive')
            BoutonSigh(
                key: Key('coupures:restaurer:${f['id']}'),
                libelle: 'Restaurer',
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () {
                  final r = SessionCaissePoste.restaurerCoupure(mg, '${f['id']}', role: c.role);
                  if (r != null) _refus(context, r);
                })
          else ...[
            BoutonSigh(key: Key('coupures:modifier:${f['id']}'), libelle: 'Modifier', taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _formulaire(context, f)),
            BoutonSigh(
                key: Key('coupures:archiver:${f['id']}'),
                libelle: 'Archiver',
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () {
                  final r = SessionCaissePoste.archiverCoupure(mg, '${f['id']}', role: c.role);
                  if (r != null) {
                    _refus(context, r);
                    return;
                  }
                  ToastsSigh.afficher(context, 'Coupure archivée (annulable : Restaurer).', type: TypeToast.info);
                }),
          ],
        ],
        colonnes: [
          ColonneTableau(cle: 'valeur', libelle: 'Valeur', droite: true, texte: (f) => m(f['valeur'])),
          ColonneTableau(cle: 'nature', libelle: 'Nature', texte: (f) => naturesCoupure['${f['nature']}'] ?? '${f['nature']}'),
          ColonneTableau(cle: 'libelle', libelle: 'Libellé', texte: (f) => '${f['libelle'] ?? ''}'),
          ColonneTableau(cle: 'aConfirmer', libelle: 'Statut', texte: (f) => f['statut'] == 'archive' ? 'Archivée' : (f['aConfirmer'] == true ? 'À confirmer' : 'Réglée par la clinique')),
        ],
      ),
    ]);
  }

  void _formulaire(BuildContext ctx, Fiche? f) {
    final ctl = ControleurFormulaire([
      const ChampDef(nom: 'valeur', libelle: 'Valeur (FCFA)', type: TypeChamp.nombre, requis: true),
      ChampDef(nom: 'nature', libelle: 'Nature', type: TypeChamp.select, requis: true, options: [for (final e in naturesCoupure.entries) OptionChamp(e.key, e.value)]),
      const ChampDef(nom: 'libelle', libelle: 'Libellé (facultatif)', col: ColChamp.plein, aide: 'Vide : « Billet de 1000 », « Pièce de 100 »…'),
    ], {'valeur': f == null ? '' : '${f['valeur']}', 'nature': f == null ? 'billet' : '${f['nature']}', 'libelle': f == null ? '' : '${f['libelle'] ?? ''}'});
    afficherModale<void>(ctx,
        titre: f == null ? 'Nouvelle coupure' : 'Modifier la coupure',
        sousTitre: 'La valeur d’une coupure déjà comptée reste gelée sur ses billetages passés',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('coupures:enregistrer'),
                  libelle: 'Enregistrer',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    final valeur = num.tryParse('${v['valeur']}'.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));
                    final r = f == null
                        ? SessionCaissePoste.creerCoupure(c.magasin, role: c.role, valeur: valeur, nature: '${v['nature']}', libelle: '${v['libelle'] ?? ''}')
                        : SessionCaissePoste.modifierCoupure(c.magasin, '${f['id']}', role: c.role, valeur: valeur, nature: '${v['nature']}', libelle: '${v['libelle'] ?? ''}');
                    if (r != null) {
                      _refus(ctx, r);
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, f == null ? 'Coupure créée.' : 'Coupure modifiée.', type: TypeToast.succes);
                  }),
            ]);
  }
}
