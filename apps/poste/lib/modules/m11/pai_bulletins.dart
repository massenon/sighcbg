import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/identite_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'pai_commun.dart';
import 'pai_pieces.dart';

/// `m11-bulletins` — « Bulletins de paie » : le registre des bulletins GÉNÉRÉS, en lecture seule (`readonly: true` de la maquette) — ils sont produits par le
/// moteur de calcul, une correction passe par la reprise du calcul de la période. Aucune commande « Nouveau », « Modifier » ni « Archiver » (ce que
/// `readonly` retire dans la maquette, pour TOUS les profils : un bulletin émis ne se réécrit ni ne s'efface). Le détail ORTB et les participations imputées voyagent avec le bulletin stocké (E682).
class EcranBulletins extends StatelessWidget with EcranMaquette {
  const EcranBulletins({super.key});

  @override
  String get titre => 'Bulletins de paie';

  @override
  String get description => 'Bulletins générés, statut de validation et édition avec l’entête officielle de la clinique.';

  static (String, TonSigh) statut(Object? s) => switch ('$s') {
        'a_valider' => ('À valider', TonSigh.attention),
        'valide' => ('Validé', TonSigh.succes),
        'diffuse' => ('Diffusé', TonSigh.navy),
        _ => ('—', TonSigh.neutre),
      };

  Widget _detail(Fiche b) {
    final v = vueDeFiche(b);
    ColonneMini col(String lib, String k, {bool droite = false}) => ColonneMini(lib, (r) => '${r[k] ?? ''}', droite: droite);
    String mf(num x) => money(x, avecDevise: false);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KpiGrilleSigh(colonnes: 2, kpis: [
        KpiSigh(libelle: 'Salaire brut', valeur: money(v.brut), icone: LucideIcons.banknote),
        KpiSigh(libelle: 'Net à payer', valeur: money(v.net), icone: LucideIcons.wallet, ton: TonSigh.succes),
      ]),
      const SizedBox(height: 16),
      DescListeSigh([
        ('Référence', v.reference),
        ('Période', v.periode),
        ('Agent', v.employe),
        ('Matricule', v.matricule),
        ('Fonction', paiFonctionLibelle(v.fonction)),
        ('Service', v.service),
        ('Catégorie', v.categorie),
        ('N° CNSS', v.cnss),
      ]),
      const SizedBox(height: 16),
      CarteSigh(
          titre: 'Gains',
          child: MiniTableauSigh(colonnes: [
            col('Rubrique', 'k'),
            col('Montant', 'm', droite: true)
          ], lignes: [
            {'k': 'Salaire de base', 'm': mf(v.salaireBase)},
            {'k': 'Prime d’ancienneté', 'm': mf(v.primeAnciennete)},
            {'k': 'Primes', 'm': mf(v.totalPrimes)},
            if (v.heuresSupMontant != 0) {'k': 'Heures supplémentaires', 'm': mf(v.heuresSupMontant)},
            {'k': 'TOTAL BRUT', 'm': mf(v.brut)},
          ])),
      const SizedBox(height: 16),
      CarteSigh(
          titre: 'Retenues',
          child: MiniTableauSigh(colonnes: [
            col('Rubrique', 'k'),
            col('Montant', 'm', droite: true)
          ], lignes: [
            if (v.sanction != 0) {'k': 'Sanction (${paiNum(v.pctSanction)} %)', 'm': mf(v.sanction)},
            {'k': 'CNSS part ouvrière', 'm': mf(v.cnssOuvriere)},
            {'k': 'ITS', 'm': mf(v.its)},
            for (final l in paiLignesOrtb(v.detailOrtb)) {'k': l.libelle, 'm': l.montant},
            if (v.aib != 0) {'k': 'AIB (${aibLibelleTaux(v.aibTaux)})', 'm': mf(v.aib)},
            if (v.avances != 0) {'k': 'Avance sur salaire', 'm': mf(v.avances)},
            if (v.prets != 0) {'k': 'Échéance de prêt', 'm': mf(v.prets)},
            if (v.participations != 0) {'k': 'Participation aux événements', 'm': mf(v.participations)},
          ])),
      if (b['statutBulletin'] == 'a_valider') ...[
        const SizedBox(height: 16),
        _AibDuBulletin(bulletin: b),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return CrudSigh(
      collection: c.magasin.collection('bulletins'),
      entite: 'bulletin',
      entiteP: 'bulletins',
      taillePage: 15,
      readonly: true,
      triInitial: 'periode',
      sensInitial: 'desc',
      intro: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: const [
            NoteSigh(
                'Les bulletins sont produits par le moteur de calcul : ils ne sont pas modifiables directement. Toute correction passe par la reprise du calcul de la période.',
                ton: TonSigh.info),
            SizedBox(height: 12),
            _OutilsLot(),
          ]),
      actionsLigneSup: (ctx, b) => [
        BoutonIcone(
            key: Key('pai:bulletin:pdf:${b['id']}'),
            icone: LucideIcons.fileDown,
            libelle: 'Enregistrer le PDF',
            onPressed: () => telechargerBulletin(ctx, vueDeFiche(b, parametres: c.magasin.collection(parCollectionParametres).toutes))),
      ],
      kpis: (rows) => [
        KpiSigh(libelle: 'Bulletins générés', valeur: nombre(rows.length), icone: LucideIcons.fileText),
        KpiSigh(libelle: 'Masse salariale brute', valeur: money(rows.fold<num>(0, (a, b) => a + n(b['brut']))), icone: LucideIcons.banknote, ton: TonSigh.info),
        KpiSigh(libelle: 'Net à payer', valeur: money(rows.fold<num>(0, (a, b) => a + n(b['net']))), icone: LucideIcons.wallet, ton: TonSigh.succes),
        KpiSigh(
            libelle: 'En attente de validation',
            valeur: nombre(rows.where((b) => b['statutBulletin'] == 'a_valider').length),
            icone: LucideIcons.hourglass,
            ton: TonSigh.attention),
      ],
      colonnes: [
        ColonneTableau(cle: 'reference', libelle: 'N°', sansCoupure: true, rendu: (_, b) => monoTexte(b['reference'])),
        const ColonneTableau(cle: 'periode', libelle: 'Période', sansCoupure: true),
        const ColonneTableau(cle: 'matricule', libelle: 'Mat.', droite: true, sansCoupure: true),
        const ColonneTableau(cle: 'employe', libelle: 'Agent'),
        const ColonneTableau(cle: 'service', libelle: 'Service'),
        ColonneTableau(cle: 'brut', libelle: 'Brut', droite: true, texte: (b) => m(b['brut']), rendu: (_, b) => cellMontant(n(b['brut']))),
        ColonneTableau(
            cle: 'sanction',
            libelle: 'Sanction',
            droite: true,
            texte: (b) => m(n(b['sanction'])),
            rendu: (_, b) => n(b['sanction']) != 0 ? cellTexte('− ${m(b['sanction'])}', couleur: JetonsShell.danger600) : cellTexte('—')),
        ColonneTableau(cle: 'totalRetenues', libelle: 'Retenues', droite: true, texte: (b) => m(b['totalRetenues']), rendu: (_, b) => cellMontant(n(b['totalRetenues']))),
        ColonneTableau(cle: 'net', libelle: 'Net à payer', droite: true, texte: (b) => m(b['net']), rendu: (_, b) => cellTexte(m(b['net']), couleur: JetonsShell.navy900, poids: FontWeight.w700)),
        ColonneTableau(
            cle: 'statutBulletin',
            libelle: 'Statut',
            texte: (b) => statut(b['statutBulletin']).$1,
            rendu: (_, b) {
              final s = statut(b['statutBulletin']);
              return BadgeSigh(s.$1, ton: s.$2);
            }),
      ],
      filtres: [
        FiltreTableau(nom: 'periode', libelle: 'Période', options: [for (var i = 0; i < 12; i++) OptionChamp(paiPeriodeLibelle(paiAnnee(c), i))]),
        filtreService(),
        const FiltreTableau(nom: 'statutBulletin', libelle: 'Statut', options: [
          OptionChamp('a_valider', 'À valider'),
          OptionChamp('valide', 'Validé'),
          OptionChamp('diffuse', 'Diffusé'),
        ]),
      ],
      detail: _detail,
      titreDetail: (b) => '${b['reference']}',
      sousTitreDetail: (b) => '${b['reference']}',
      etat: (ctx, b) => imprimerBulletin(ctx, vueDeFiche(b, parametres: c.magasin.collection(parCollectionParametres).toutes)),
    );
  }
}

/// L'AIB D'UN BULLETIN À VALIDER (décision du 01/12/2026) : le taux général s'applique d'office ; l'agent qui écrit les bulletins peut en saisir un autre pour CE bulletin
/// (décimal permis, 0 = pas d'AIB). Le net et le total des retenues suivent ; la modification est journalisée. Un bulletin validé est figé (la commande est absente).
class _AibDuBulletin extends StatefulWidget {
  const _AibDuBulletin({required this.bulletin});
  final Fiche bulletin;
  @override
  State<_AibDuBulletin> createState() => _EtatAibDuBulletin();
}

class _EtatAibDuBulletin extends State<_AibDuBulletin> {
  late final TextEditingController _taux = TextEditingController(text: aibLibelleTaux(nombreOuZero(widget.bulletin['aibTaux'])).replaceAll(' %', ''));

  @override
  void dispose() {
    _taux.dispose();
    super.dispose();
  }

  void _enregistrer(ContexteEcran c) {
    final r = paiModifierAibBulletin(widget.bulletin, _taux.text);
    if (r.refus != null) {
      ToastsSigh.afficher(context, 'AIB non modifiée.', type: TypeToast.erreur, detail: r.refus);
      return;
    }
    final col = c.magasin.collection('bulletins');
    col.mettreAJour(widget.bulletin['id'], r.maj!);
    ToastsSigh.afficher(context, 'AIB du bulletin modifiée.',
        type: TypeToast.succes, detail: '${aibLibelleTaux(r.maj!['aibTaux'] as num)} : ${money(r.maj!['aib'] as num)} ; net à payer ${money(r.maj!['net'] as num)}.');
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (!c.droit.editer) return const SizedBox.shrink();
    return CarteSigh(
        titre: 'AIB de ce bulletin',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Le taux général de l’AIB sur les salaires (Paramètres, famille « AIB ») s’applique d’office. Pour ce bulletin, saisir un autre taux (décimal permis, 0 = pas d’AIB).',
              style: TextStyle(fontSize: 13, color: JetonsShell.slate500)),
          const SizedBox(height: 8),
          Row(children: [
            SizedBox(
                width: 140,
                child: TextField(
                    key: const Key('pai:aib:taux'),
                    controller: _taux,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Taux (%)', isDense: true))),
            const SizedBox(width: 12),
            BoutonSigh(key: const Key('pai:aib:enregistrer'), libelle: 'Appliquer ce taux', icone: LucideIcons.percent, onPressed: () => _enregistrer(c)),
          ]),
        ]));
  }
}

/// LES OUTILS DU LOT d'une période : tous ses bulletins en PDF (un fichier par bulletin, « Enregistrer sous » ouvert sur Téléchargements) et le FICHIER DE VIREMENT
/// (format générique, à valider par la banque avant tout envoi).
class _OutilsLot extends StatefulWidget {
  const _OutilsLot();
  @override
  State<_OutilsLot> createState() => _EtatOutilsLot();
}

class _EtatOutilsLot extends State<_OutilsLot> {
  ControleurFormulaire? _mois;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _mois ??= selecteurMois(ContexteEcran.of(context), 'Période du lot', optionsMoisCap(paiAnnee(ContexteEcran.of(context))));
  }

  @override
  void dispose() {
    _mois?.dispose();
    super.dispose();
  }

  List<Fiche> _lot(ContexteEcran c) {
    final periode = paiPeriodeLibelle(paiAnnee(c), moisChoisi(_mois!));
    return trierPar([for (final b in c.magasin.collection('bulletins').actives) if (b['periode'] == periode) b], (b) => b['employe']);
  }

  void _pdf(BuildContext ctx, ContexteEcran c) {
    final lot = _lot(c);
    if (lot.isEmpty) {
      ToastsSigh.afficher(ctx, 'Aucun bulletin pour cette période.', type: TypeToast.info);
      return;
    }
    final parametres = c.magasin.collection(parCollectionParametres).toutes;
    afficherApercuLot(ctx, [for (final b in lot) pieceBulletin(c, vueDeFiche(b, parametres: parametres))]);
  }

  Future<void> _virement(BuildContext ctx, ContexteEcran c) async {
    final periode = paiPeriodeLibelle(paiAnnee(c), moisChoisi(_mois!));
    final lot = [for (final b in _lot(c)) if (b['statutBulletin'] != 'a_valider') b];
    if (lot.isEmpty) {
      ToastsSigh.afficher(ctx, 'Aucun bulletin validé pour $periode.', type: TypeToast.info, detail: 'Le fichier de virement ne porte que des bulletins validés par la Direction.');
      return;
    }
    final f = paiFichierVirement(lot, c.magasin.collection('personnel').toutes, periode: periode, emetteur: identiteImprimeeDe(c.magasin, c.aujourdhui).nom);
    try {
      final chemin = await ImpressionPoste.enregistrerTexte(f.contenu, 'virement-salaires-${periode.toLowerCase().replaceAll(' ', '-')}.csv');
      if (!ctx.mounted) return;
      if (chemin == null) {
        ToastsSigh.afficher(ctx, 'Enregistrement annulé : aucun fichier n’a été écrit.', type: TypeToast.info);
        return;
      }
      c.magasin.journaliser('Fichier de virement des salaires', 'M11', 'BulletinPaie', periode, null, {'lignes': lot.length, 'total': f.total});
      ToastsSigh.afficher(ctx, 'Fichier de virement enregistré ($paiAvisFormatVirement).',
          type: f.sansCompte.isEmpty ? TypeToast.succes : TypeToast.attention,
          detail: f.sansCompte.isEmpty ? chemin : '$chemin — sans numéro de compte à la fiche : ${f.sansCompte.join(', ')}.');
    } catch (e) {
      if (ctx.mounted) ToastsSigh.afficher(ctx, 'Enregistrement impossible.', type: TypeToast.erreur, detail: '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return barrePeriode(_mois!, [
      BoutonSigh(key: const Key('pai:lot:pdf'), libelle: 'Bulletins du lot (PDF)', icone: LucideIcons.files, variante: VarianteBouton.secondaire, onPressed: () => _pdf(context, c)),
      if (c.droit.editer)
        BoutonSigh(key: const Key('pai:lot:virement'), libelle: 'Fichier de virement', icone: LucideIcons.landmark, variante: VarianteBouton.secondaire, onPressed: () => _virement(context, c)),
    ]);
  }
}
