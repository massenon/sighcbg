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
import '../cfg/cfa_versements.dart' show cfaOngletTypesVersement, cfaOngletModalitesVersement;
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
  String get description => 'Compte du coffre, fond de caisse fixe, coupures du franc CFA, réserve de liquidité, types de règlement et opérateurs Mobile Money.';

  @override
  String get regle =>
      'Ces valeurs ne sont écrites dans aucune règle : elles se lisent ici, en base, avec un défaut, et se versionnent par date. Le compte du coffre est vide tant que le comptable ne l’a pas arrêté : l’alimentation de caisse est alors refusée en le disant. Les coupures du franc CFA sont des valeurs d’attente, à confirmer par la Direction.';

  static const _cles = [
    cleCaisseCompteCoffre,
    cleCaisseFondFixe,
    cleCaisseReserveLiquidite,
    // Le règlement différé (Direction, 01/12/2026) : durée maximale et plafond du reste dû, réglés ici comme les autres paramètres de caisse.
    cleCaisseDiffereJoursMax,
    cleCaisseDifferePlafond,
    // REMISES AUTORISÉES (Direction, 08/12/2026, remplace « on ne fait pas de remise » du 01/12/2026) : le plafond sans validation, en % et en montant (valeurs à valider).
    cleCaisseSeuilRemisePct,
    cleCaissePlafondRemiseMontant,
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
        listenable: Listenable.merge([mg.collection(parCollectionParametres), mg.collection(parCollectionUsages), mg.collection(colCoupuresCaisse), mg.collection('comptes'), mg.collection(colGuichetsCaisse), mg.collection(colPlafondsDecaissement)]),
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
                'Valeurs d’attente : le compte du coffre, le fond fixe et la réserve de liquidité ne sont pas arrêtés ; les coupures du franc CFA sont à confirmer. Les types de règlement et les opérateurs Mobile Money, validés par la Direction, se tiennent en bas de cet écran.',
                key: Key('parametres-caisse:note'),
                ton: TonSigh.info,
                icone: LucideIcons.info),
            const SizedBox(height: 16),
            for (final cle in _cles)
              if (affiches[cle] != null) ...[_CarteParametre(c: c, p: affiches[cle]!), const SizedBox(height: 12)],
            const SizedBox(height: 4),
            _Coupures(c: c),
            // GUICHETS ET PLAFONDS DE DÉCAISSEMENT (06/12/2026) : des fiches SAISIES par la clinique, datées ; aucune valeur n'est proposée d'office.
            const SizedBox(height: 16),
            _Guichets(c: c),
            const SizedBox(height: 16),
            _Plafonds(c: c),
            // Direction, 01/12/2026 : les types de règlement (Espèces, TPE, Mobile Money) et les opérateurs (MTN, Moov, Celtiis), validés, se tiennent ICI (ajouter, modifier, archiver) ;
            // la même collection sert le guichet de la caisse et les autres écrans de règlement : un changement s'y voit aussitôt.
            const SizedBox(height: 16),
            KeyedSubtree(key: const Key('parametres-caisse:types'), child: cfaOngletTypesVersement(ctx)),
            const SizedBox(height: 16),
            KeyedSubtree(key: const Key('parametres-caisse:operateurs'), child: cfaOngletModalitesVersement(ctx)),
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
  if (d.cle == cleCaisseDiffereJoursMax) return '$v jours';
  if (d.cle == cleCaisseDifferePlafond) return v is num && v > 0 ? '${money(v)} par facture' : 'Aucun plafond (illimité)';
  if (d.cle == cleCaisseSeuilRemisePct) return '${v is num && v == v.roundToDouble() ? v.round() : v} % de la pièce';
  if (d.cle == cleCaissePlafondRemiseMontant) return v is num && v > 0 ? '${money(v)} par pièce' : 'Aucun plafond en montant';
  return v is num ? money(v) : '$v';
}

class _CarteParametre extends StatelessWidget {
  const _CarteParametre({required this.c, required this.p});
  final ContexteEcran c;
  final ParametreAffiche p;

  DefinitionParametre get d => p.definition;

  /// Le statut dit à l'écran : une valeur jamais réglée est un défaut d'attente ; le seuil est une PROPOSITION.
  String get _statut {
    if (p.origine == 'defaut') {
      // Décision de la Direction du 08/12/2026 : le plafond des remises est double, 10 % OU 10 000 FCFA (graine datée, modifiable).
      return d.cle == cleCaisseSeuilRemisePct || d.cle == cleCaissePlafondRemiseMontant ? 'Décision de la Direction' : 'Valeur d’attente (à valider)';
    }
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
        ChampDef(nom: 'valeur', libelle: d.cle == cleCaisseSeuilRemisePct ? 'Nouveau seuil (% du brut de la pièce, de 0 à 100)' : (d.cle == cleCaisseDiffereJoursMax ? 'Nouvelle durée maximale (jours, de 1 à 365)' : (d.cle == cleCaisseDifferePlafond ? 'Nouveau plafond (FCFA, 0 : aucun plafond)' : 'Nouvelle valeur (FCFA)')), type: TypeChamp.nombre, requis: true),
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
            // « Archiver » retiré des écrans « Encaissements & caisse » (utilisateur, 11/12/2026) ; « Restaurer » reste pour une fiche déjà archivée.
            if (!c.archivageFerme)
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

void _refusReglage(BuildContext ctx, RefusSession r) => ToastsSigh.afficher(ctx, '${r.code} : ${r.motif}', type: TypeToast.erreur, detail: r.geste, duree: const Duration(seconds: 10));

/// LES GUICHETS de la clinique (caisse centrale, urgences, pharmacie…) et leur RATTACHEMENT : le service et les postes (étiquettes de poste) qui en relèvent. La liste est
/// celle que la clinique saisit : aucun guichet n'est écrit ici. Archivage annulable (RG-14).
class _Guichets extends StatelessWidget {
  const _Guichets({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) {
    final mg = c.magasin;
    final lignes = mg.collection(colGuichetsCaisse).toutes;
    final ici = SessionCaissePoste.guichet(mg);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Expanded(child: Text('Guichets de caisse', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
        BoutonSigh(key: const Key('guichets:nouveau'), libelle: 'Nouveau guichet', icone: LucideIcons.plus, onPressed: () => _formulaire(context, null)),
      ]),
      const SizedBox(height: 8),
      NoteSigh(
          ici == null
              ? 'Ce poste (${mg.poste.isEmpty ? 'sans étiquette' : mg.poste}) n’est rattaché à aucun guichet.'
              : 'Ce poste (${mg.poste}) est rattaché au guichet « ${ici['libelle']} ».',
          key: const Key('guichets:ce-poste'),
          icone: LucideIcons.monitor),
      const SizedBox(height: 8),
      TableauSigh(
        titre: 'Guichets et rattachement',
        lignes: lignes,
        taillePage: 10,
        triInitial: 'libelle',
        nomExport: 'guichets-de-caisse',
        messageVide: 'Aucun guichet saisi.',
        indiceVide: 'La liste des guichets (caisse centrale, urgences, pharmacie…) est à saisir par la clinique.',
        selectionnable: false,
        actionsLigne: (context, f) => [
          if (f['statut'] != 'archive') BoutonSigh(key: Key('guichets:modifier:${f['id']}'), libelle: 'Modifier', taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _formulaire(context, f)),
          // « Archiver » retiré des écrans « Encaissements & caisse » (utilisateur, 11/12/2026) ; « Restaurer » reste pour une fiche déjà archivée.
          if (f['statut'] == 'archive' || !c.archivageFerme)
          BoutonSigh(
              key: Key('guichets:${f['statut'] == 'archive' ? 'restaurer' : 'archiver'}:${f['id']}'),
              libelle: f['statut'] == 'archive' ? 'Restaurer' : 'Archiver',
              taille: TailleBouton.sm,
              variante: VarianteBouton.secondaire,
              onPressed: () {
                final r = SessionCaissePoste.archiverGuichet(mg, '${f['id']}', role: c.role, restaurer: f['statut'] == 'archive');
                if (r != null) _refusReglage(context, r);
              }),
        ],
        colonnes: [
          const ColonneTableau(cle: 'libelle', libelle: 'Guichet'),
          ColonneTableau(cle: 'service', libelle: 'Service de rattachement', texte: (f) => '${f['service'] ?? '—'}'),
          ColonneTableau(cle: 'postes', libelle: 'Postes rattachés', texte: (f) => ((f['postes'] as List?) ?? const []).isEmpty ? '—' : (f['postes'] as List).join(', ')),
          ColonneTableau(cle: 'depuis', libelle: 'Depuis le', texte: (f) => dateDe(f['depuis'])),
          ColonneTableau(cle: 'statut', libelle: 'Statut', texte: (f) => f['statut'] == 'archive' ? 'Archivé' : 'En service'),
        ],
      ),
    ]);
  }

  void _formulaire(BuildContext ctx, Fiche? f) {
    final mg = c.magasin;
    final ctl = ControleurFormulaire([
      const ChampDef(nom: 'libelle', libelle: 'Libellé du guichet', requis: true, indicatif: 'Caisse centrale'),
      const ChampDef(nom: 'service', libelle: 'Service de rattachement (facultatif)'),
      ChampDef(nom: 'postes', libelle: 'Postes rattachés (étiquettes séparées par une virgule)', col: ColChamp.plein, aide: 'L’étiquette de ce poste : ${mg.poste.isEmpty ? 'aucune' : mg.poste}.'),
    ], {
      'libelle': '${f?['libelle'] ?? ''}',
      'service': '${f?['service'] ?? ''}',
      'postes': ((f?['postes'] as List?) ?? const []).join(', '),
    });
    afficherModale<void>(ctx,
        titre: f == null ? 'Nouveau guichet' : 'Modifier le guichet',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('guichets:enregistrer'),
                  libelle: 'Enregistrer',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final r = SessionCaissePoste.enregistrerGuichet(mg,
                        role: c.role,
                        libelle: '${v['libelle'] ?? ''}',
                        service: '${v['service'] ?? ''}',
                        postes: [for (final p in '${v['postes'] ?? ''}'.split(',')) if (p.trim().isNotEmpty) p.trim()],
                        maintenant: c.aujourdhui,
                        id: f == null ? null : '${f['id']}');
                    if (r != null) {
                      _refusReglage(ctx, r);
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, f == null ? 'Guichet créé.' : 'Guichet modifié.', type: TypeToast.succes);
                  }),
            ]);
  }
}

/// LE PLAFOND DE DÉCAISSEMENT PAR CAISSIER : une fiche DATÉE par caissier (la plus récente à la date vaut ; l'historique reste lisible). Sans fiche, AUCUN plafond n'est
/// appliqué à ce caissier, et l'écran le dit : aucun montant n'est proposé d'office.
class _Plafonds extends StatelessWidget {
  const _Plafonds({required this.c});
  final ContexteEcran c;

  /// Les comptes dont le rôle détient « Tenir sa caisse » : ceux à qui un plafond peut s'appliquer.
  List<({String cle, String nom})> _caissiers() {
    final g = gestesEcran(c);
    return [
      for (final u in c.magasin.collection('utilisateurs').actives)
        if (u['actif'] != false && '${u['role'] ?? ''}'.isNotEmpty && g.peut('${u['role']}', gesteCaisseSession)) (cle: '${u['id']}', nom: '${u['nomComplet'] ?? u['identifiant'] ?? u['id']}')
    ];
  }

  @override
  Widget build(BuildContext context) {
    final mg = c.magasin;
    final jour = parametreDateIso(c.aujourdhui);
    final fiches = mg.collection(colPlafondsDecaissement).toutes;
    final lignes = [...fiches]..sort((a, b) => '${b['depuis']}'.compareTo('${a['depuis']}'));
    final sans = [for (final u in _caissiers()) if (plafondDecaissementDe(fiches, caissier: u.cle, date: jour) == null) u.nom];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Expanded(child: Text('Plafond de décaissement par caissier', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
        BoutonSigh(key: const Key('plafonds:nouveau'), libelle: 'Régler un plafond', icone: LucideIcons.plus, onPressed: () => _formulaire(context)),
      ]),
      const SizedBox(height: 8),
      NoteSigh(
          sans.isEmpty
              ? 'Chaque caissier a un plafond en vigueur.'
              : 'Sans plafond réglé (une sortie de caisse n’est alors limitée que par les espèces du tiroir) : ${sans.join(', ')}. Le montant est à arrêter par la Direction.',
          key: const Key('plafonds:sans'),
          ton: sans.isEmpty ? TonSigh.info : TonSigh.attention,
          icone: LucideIcons.shieldCheck),
      const SizedBox(height: 8),
      TableauSigh(
        titre: 'Plafonds réglés (le plus récent à la date vaut)',
        lignes: lignes,
        taillePage: 10,
        nomExport: 'plafonds-de-decaissement',
        messageVide: 'Aucun plafond réglé.',
        selectionnable: false,
        colonnes: [
          ColonneTableau(cle: 'caissierNom', libelle: 'Caissier', texte: (f) => '${f['caissierNom'] ?? f['caissier']}'),
          ColonneTableau(cle: 'montant', libelle: 'Plafond par opération', droite: true, texte: (f) => m(f['montant'])),
          ColonneTableau(cle: 'depuis', libelle: 'À partir du', texte: (f) => dateDe(f['depuis'])),
          ColonneTableau(cle: 'vigueur', libelle: 'En vigueur', texte: (f) => plafondDecaissementDe(fiches, caissier: '${f['caissier']}', date: jour) == f['montant'] && '${f['depuis']}'.compareTo(jour) <= 0 ? 'Oui' : '—'),
          ColonneTableau(cle: 'auteur', libelle: 'Réglé par', texte: (f) => '${f['auteur'] ?? '—'}'),
        ],
      ),
    ]);
  }

  void _formulaire(BuildContext ctx) {
    final caissiers = _caissiers();
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'caissier', libelle: 'Caissier', type: TypeChamp.select, requis: true, recherche: true, sansPreselection: true, options: [for (final u in caissiers) OptionChamp(u.cle, u.nom)]),
      const ChampDef(nom: 'montant', libelle: 'Plafond par opération (FCFA)', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'depuis', libelle: 'À partir du', type: TypeChamp.date, requis: true),
    ], {
      'depuis': parametreDateIso(c.aujourdhui),
    });
    afficherModale<void>(ctx,
        titre: 'Régler un plafond de décaissement',
        sousTitre: 'Une nouvelle fiche datée : la précédente reste à l’historique',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('plafonds:enregistrer'),
                  libelle: 'Enregistrer',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final r = SessionCaissePoste.poserPlafond(c.magasin,
                        role: c.role,
                        caissier: '${v['caissier'] ?? ''}',
                        nomCaissier: caissiers.where((u) => u.cle == '${v['caissier']}').map((u) => u.nom).firstOrNull ?? '',
                        montant: num.tryParse('${v['montant']}'.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.')),
                        depuis: '${v['depuis'] ?? ''}');
                    if (r != null) {
                      _refusReglage(ctx, r);
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Plafond réglé.', type: TypeToast.succes);
                  }),
            ]);
  }
}
