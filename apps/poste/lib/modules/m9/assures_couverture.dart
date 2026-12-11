import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m1/commun_m1.dart' show convertirSaisie;
import '../m1/patients.dart' show ouvrirCouvertures;
import 'commun.dart';

/// LA COUVERTURE D'UN DOSSIER SE GÈRE À « ASSURÉS ET CARTES » (Direction, 08/12/2026) : la section « Couverture assurance (M9) » et l'« Assurance complémentaire (rang 2,
/// facultative) » quittent la page d'ouverture du dossier patient. Les MÊMES champs, les MÊMES règles et les MÊMES données : la première couverture s'écrit à l'historique
/// (`couverturesAssurance`, rang 1 et rang 2 facultatif) par `ouvrirCouvertures` (règle du domaine `assCouverturesOuverture`), la fiche du dossier reflète l'assurance principale
/// (compagnie, police, expiration de la carte), le taux vient de la convention (cascade). Un dossier ouvert sans couverture reste payant intégral jusqu'à l'ajout.

/// Les champs de l'assurance PRINCIPALE (rang 1). [premiere] : la couverture s'enregistre pour la première fois (matricule et début de couverture s'y saisissent) ;
/// [compagnieRequise] : l'ajout depuis « Assurés et cartes » n'a de sens qu'avec une compagnie.
List<ChampDef> champsCouverturePrincipale(ContexteEcran c, {required bool premiere, bool compagnieRequise = false}) => [
      ChampDef(
          nom: 'assureur',
          libelle: 'Compagnie d’assurance',
          type: TypeChamp.select,
          requis: compagnieRequise,
          options: [for (final a in c.magasin.collection('assureurs').actives) OptionChamp('${a['code']}', '${a['nom']}')]),
      const ChampDef(nom: 'numeroPolice', libelle: 'Numéro de police'),
      // LE TAUX NE SE SAISIT PAS (Direction, 06/12/2026) : il vient de la convention (cascade des taux).
      if (premiere) ...[
        const ChampDef(nom: 'matricule', libelle: 'Matricule de l’assuré'),
        const ChampDef(nom: 'couvertureDebut', libelle: 'Début de la couverture', type: TypeChamp.date, aide: 'Vide : la couverture vaut depuis l’ouverture du dossier.'),
      ],
      // Le taux n'est plus SAISI : le champ reste, VERROUILLÉ, et dit le taux par défaut de la convention quand elle en porte un (sinon « selon la convention »).
      const ChampDef(
          nom: 'tauxConvention',
          libelle: 'Taux de prise en charge (%)',
          lectureSeule: true,
          indicatif: 'selon la convention',
          aide: 'Le taux s’applique ligne par ligne selon la convention (cascade).'),
      const ChampDef(
          nom: 'carteExpiration',
          libelle: 'Expiration de la carte',
          type: TypeChamp.date,
          aide: 'Au-delà de cette date, la facturation est intégrale au patient.'),
    ];

/// Les champs de l'assurance COMPLÉMENTAIRE (rang 2, facultative).
List<ChampDef> champsCouvertureComplementaire(ContexteEcran c) => [
      const ChampDef.section('Assurance complémentaire (rang 2, facultative)'),
      ChampDef(
          nom: 'assureur2',
          libelle: 'Compagnie complémentaire',
          type: TypeChamp.select,
          sansPreselection: true,
          indicatif: '— Aucune —',
          options: [const OptionChamp('', '— Aucune —'), for (final a in c.magasin.collection('assureurs').actives) OptionChamp('${a['code']}', '${a['nom']}')],
          aide: 'Une mutuelle qui prend en charge une part du ticket modérateur laissé par l’assurance principale.'),
      const ChampDef(nom: 'numeroPolice2', libelle: 'Numéro de police (complémentaire)'),
      const ChampDef(nom: 'matricule2', libelle: 'Matricule (complémentaire)'),
      const ChampDef(nom: 'couvertureDebut2', libelle: 'Début de la couverture complémentaire', type: TypeChamp.date),
      const ChampDef(nom: 'carteExpiration2', libelle: 'Expiration de la carte complémentaire', type: TypeChamp.date),
    ];

/// On ne saisit pas ce qu'on n'a pas le droit de lire (même règle que le dossier patient) ; une section vidée disparaît.
List<ChampDef> _lisibles(ContexteEcran c, List<ChampDef> tous) {
  final a = AccesSensible.de(c);
  final garde = [
    for (final d in tous)
      if (d.type == TypeChamp.section || a.peutLireChamp(d.nom)) d
  ];
  return [
    for (var i = 0; i < garde.length; i++)
      if (garde[i].type != TypeChamp.section || (i + 1 < garde.length && garde[i + 1].type != TypeChamp.section)) garde[i]
  ];
}

String? _nomCompagnie(ContexteEcran c, Object? code) =>
    c.magasin.collection('assureurs').actives.where((a) => '${a['code']}' == '${code ?? ''}').firstOrNull?['nom'] as String?;

Object? _ouNul(Object? v) => v == null || '$v'.trim().isEmpty ? null : v;

/// Le refus NOMMÉ de l'ARCHIVAGE d'une couverture qui a DÉJÀ servi à une facture (Direction, 08/12/2026 : la correction, elle, est permise et datée) ; le geste est « Changer d'assurance ».
const String codeCouvertureFacturee = 'COUVERTURE_DEJA_FACTUREE';

({String code, String motif, String geste})? refusCouvertureFacturee(ContexteEcran c, Fiche p) {
  final facturee = assFacturesAssurance(actives(c, 'factures')).any((f) => f['patientId'] == p['id'] && (num.tryParse('${f['partAssurance'] ?? 0}') ?? 0) > 0);
  if (!facturee) return null;
  return (
    code: codeCouvertureFacturee,
    motif: 'Cette couverture a déjà servi à une facture : elle ne s’archive pas, elle se clôt (elle doit rester lisible sur les pièces émises).',
    geste: 'Utiliser « Changer d’assurance » : la couverture en cours est close à la veille de la date d’effet et reste lisible sur les factures déjà émises.',
  );
}

/// AJOUTER une couverture (bouton « Ajouter » de « Assurés et cartes ») : le patient se choisit par recherche parmi les dossiers SANS couverture, puis l'assurance principale et,
/// facultative, la complémentaire. Écriture : appelée seulement si `droit.editer`.
///
/// Depuis la CAISSE (décision de l'utilisateur du 10/12/2026) : la même modale, le dossier [patient] déjà choisi ; [apres] reçoit le dossier une fois la couverture écrite (la caisse
/// en informe le responsable des assurances). Le souscripteur (convention) se choisit ici : il est reporté sur le dossier, comme à « Assurés et cartes ».
/// [apres] reçoit aussi la date d'effet (le début de la couverture saisie, vide sinon) : les factures émises depuis se régularisent (10/12/2026).
void ajouterCouverture(BuildContext ctx, {Fiche? patient, void Function(Fiche patient, String depuis)? apres}) {
  final c = ContexteEcran.of(ctx);
  final sans = trierPar([for (final p in actives(c, 'patients')) if (!patVrai(p['assureur'])) p], (p) => '${p['nom']} ${p['prenom']}');
  final souscripteurs = trierPar(actives(c, 'souscripteurs'), (s) => '${s['nom'] ?? ''}');
  final defs = _lisibles(c, [
    ChampDef(
        nom: 'patientId',
        libelle: 'Patient',
        type: TypeChamp.select,
        requis: true,
        recherche: true,
        col: ColChamp.plein,
        indicatif: 'Rechercher un dossier (nom, prénom ou code)…',
        options: [for (final p in sans) OptionChamp('${p['id']}', '${p['nom']} ${p['prenom']} — ${p['code']}')],
        aide: 'Seuls les dossiers sans couverture en cours sont proposés : celle d’un assuré change par « Changer d’assurance ».'),
    const ChampDef.section('Couverture assurance (M9)'),
    ...champsCouverturePrincipale(c, premiere: true, compagnieRequise: true),
    ChampDef(
        nom: 'souscripteurId',
        libelle: 'Souscripteur (convention)',
        type: TypeChamp.select,
        sansPreselection: true,
        options: [const OptionChamp('', '—'), for (final s in souscripteurs) OptionChamp('${s['id']}', '${s['nom'] ?? s['id']}')],
        aide: 'L’employeur ou l’organisme qui a souscrit le contrat : sa convention donne les taux.'),
    ...champsCouvertureComplementaire(c),
  ]);
  final ctl = ControleurFormulaire(defs, {'patientId': patient == null ? '' : '${patient['id']}'});
  afficherModale<void>(ctx,
      titre: 'Ajouter une couverture',
      sousTitre: 'La couverture s’enregistre à l’historique du dossier ; le taux vient de la convention. Sans couverture, le patient paie l’intégralité.',
      taille: TailleModale.lg,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('couverture:ajouter'),
                libelle: 'Enregistrer la couverture',
                icone: LucideIcons.save,
                onPressed: () {
                  final brut = ctl.valider();
                  if (brut == null) {
                    ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  final p0 = c.magasin.collection('patients').parId(brut['patientId']);
                  if (p0 == null) return;
                  final saisie = convertirSaisie(defs, brut);
                  // Le souscripteur choisi : reporté sur le dossier, il entre aussi dans la couverture (la règle d'ouverture le lit sur le dossier).
                  final souscripteur = '${saisie['souscripteurId'] ?? ''}'.trim();
                  final p = souscripteur.isEmpty ? p0 : {...p0, 'souscripteurId': souscripteur};
                  // Les MÊMES contrôles qu'à l'ouverture du dossier (complémentaire sans principale : refus nommé), AVANT toute écriture.
                  final refus = ouvrirCouvertures(c, p, saisie, controleSeul: true);
                  if (refus != null) {
                    ToastsSigh.afficher(ctx, refus, type: TypeToast.erreur, duree: const Duration(seconds: 10));
                    return;
                  }
                  ouvrirCouvertures(c, p, saisie);
                  // La fiche du dossier reflète l'assurance principale, comme à l'ouverture (compagnie, police, expiration de la carte).
                  c.magasin.collection('patients').mettreAJour(p['id'], {
                    'assureur': saisie['assureur'],
                    'assureurNom': _nomCompagnie(c, saisie['assureur']),
                    'numeroPolice': saisie['numeroPolice'] ?? '',
                    'carteExpiration': saisie['carteExpiration'] ?? '',
                    if (souscripteur.isNotEmpty) 'souscripteurId': souscripteur,
                  });
                  fermer();
                  ToastsSigh.afficher(ctx, 'Couverture enregistrée pour ${p['nom']} ${p['prenom']}.', type: TypeToast.succes, detail: '${p['code']}');
                  apres?.call(p, '${saisie['couvertureDebut'] ?? ''}');
                }),
          ]);
}

/// MODIFIER la couverture en cours (une erreur de saisie : police, matricule, début, expiration de la carte) et, facultative, ajouter ou corriger la complémentaire. La compagnie ne
/// change pas ici (« Changer d'assurance ») ; une couverture déjà facturée SE CORRIGE (Direction, 08/12/2026), chaque correction datée et tracée, les factures émises inchangées.
/// Écriture : appelée seulement si `droit.editer`.
/// [apres] (10/12/2026) : appelé après une correction, avec la date d'effet (le début de la couverture corrigée) : les factures déjà émises depuis se régularisent.
void modifierCouverture(BuildContext ctx, Fiche p, {void Function(Fiche patient, String depuis)? apres}) {
  final c = ContexteEcran.of(ctx);
  final cou = c.magasin.collection('couverturesAssurance');
  final c1 = assCouvertureEnCours(p['id'], cou.actives);
  final c2 = assCouvertureEnCours(p['id'], cou.actives, rang: 2);
  final defs = _lisibles(c, [
    ChampDef(nom: 'compagnie', libelle: 'Compagnie d’assurance', lectureSeule: true, aide: 'La compagnie change par « Changer d’assurance » (la couverture en cours est close, jamais écrasée).'),
    ...champsCouverturePrincipale(c, premiere: true).where((d) => d.nom != 'assureur'),
    ...champsCouvertureComplementaire(c).where((d) => c2 == null || d.nom != 'assureur2'),
  ]);
  final ctl = ControleurFormulaire(defs, {
    'compagnie': '${p['assureurNom'] ?? p['assureur'] ?? ''}',
    'numeroPolice': '${p['numeroPolice'] ?? ''}',
    'matricule': '${c1?['matricule'] ?? ''}',
    'couvertureDebut': '${c1?['debut'] ?? ''}',
    'carteExpiration': '${p['carteExpiration'] ?? ''}',
    'assureur2': '${c2?['assureur'] ?? ''}',
    'numeroPolice2': '${c2?['numeroPolice'] ?? ''}',
    'matricule2': '${c2?['matricule'] ?? ''}',
    'couvertureDebut2': '${c2?['debut'] ?? ''}',
    'carteExpiration2': '${c2?['carteExpiration'] ?? ''}',
  });
  afficherModale<void>(ctx,
      titre: 'Modifier la couverture',
      sousTitre: '${p['nom']} ${p['prenom']} — ${p['code']}',
      taille: TailleModale.lg,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('couverture:modifier'),
                libelle: 'Enregistrer',
                icone: LucideIcons.save,
                onPressed: () {
                  final brut = ctl.valider();
                  if (brut == null) {
                    ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  final s = convertirSaisie(defs, brut);
                  String t(Object? v) => '${v ?? ''}'.trim();
                  final principaleChange = t(s['numeroPolice']) != t(p['numeroPolice']) ||
                      t(s['carteExpiration']) != t(p['carteExpiration']) ||
                      t(s['matricule']) != t(c1?['matricule']) ||
                      t(s['couvertureDebut']) != t(c1?['debut']);
                  final complementaireChange = c2 != null &&
                      (t(s['numeroPolice2']) != t(c2['numeroPolice']) ||
                          t(s['matricule2']) != t(c2['matricule']) ||
                          t(s['couvertureDebut2']) != t(c2['debut']) ||
                          t(s['carteExpiration2']) != t(c2['carteExpiration']));
                  // LA CORRECTION EST PERMISE APRÈS UNE FACTURE (Direction, 08/12/2026) : police, matricule, dates et complémentaire se corrigent ; chaque correction est DATÉE et garde
                  // l'état d'avant (`corrections`), le journal la trace, et les factures émises ne changent pas (elles portent ce qu'elles ont figé). Seuls le changement de compagnie et
                  // l'archivage d'une couverture déjà facturée passent par « Changer d'assurance ».
                  Map<String, Object?> correction(Fiche? avant, Map<String, Object?> apres) => {
                        'corrections': [
                          ...((avant?['corrections'] as List?) ?? const []),
                          {
                            'le': c.aujourdhui.toIso8601String(),
                            'par': acteur(c).nom,
                            'avant': {for (final k in apres.keys) k: avant?[k]},
                            'apres': apres,
                          },
                        ],
                      };
                  // Une complémentaire NOUVELLE : la même règle qu'à l'ouverture (sur la principale en cours), seule la ligne de rang 2 s'écrit.
                  final nouvelles = c2 == null && patVrai(s['assureur2'])
                      ? assCouverturesOuverture({...p}, {...s, 'assureur': p['assureur']}, c.aujourdhui, assureurs: actives(c, 'assureurs'), auteur: acteur(c).nom)
                          .couvertures
                          .where((x) => rangCouverture(x) == 2)
                          .toList()
                      : const <Fiche>[];
                  final annulers = <VoidCallback>[];
                  if (principaleChange) {
                    final champs = {
                      'numeroPolice': _ouNul(s['numeroPolice']),
                      'matricule': _ouNul(s['matricule']),
                      'debut': _ouNul(s['couvertureDebut']),
                      'carteExpiration': _ouNul(s['carteExpiration']),
                    };
                    final maj = {
                      ...champs,
                      'modifiePar': acteur(c).nom,
                      'modifieLe': c.aujourdhui.toIso8601String(),
                    };
                    if (c1 != null) {
                      annulers.add(cou.mettreAJour(c1['id'], {...maj, ...correction(c1, champs)}));
                    } else {
                      // La couverture ne vivait que sur la fiche du dossier : elle entre à l'historique, corrigée (comme la reprise de « Changer d'assurance »).
                      final ins = cou.inserer({
                        'patientId': p['id'],
                        'patientCode': p['code'],
                        'patient': '${p['nom']} ${p['prenom']}',
                        'assureur': p['assureur'],
                        'assureurNom': p['assureurNom'] ?? _nomCompagnie(c, p['assureur']),
                        'souscripteurId': _ouNul(p['souscripteurId']),
                        'fin': null,
                        'motif': 'Couverture reprise du dossier, corrigée à « Assurés et cartes »',
                        'creePar': acteur(c).nom,
                        'creeLe': c.aujourdhui.toIso8601String(),
                        ...maj,
                        // L'état d'avant est celui que portait la fiche du dossier.
                        ...correction({'numeroPolice': p['numeroPolice'], 'carteExpiration': p['carteExpiration']}, champs),
                      }, prefixe: 'COU');
                      annulers.add(ins.annuler);
                    }
                    annulers.add(c.magasin.collection('patients').mettreAJour(p['id'], {'numeroPolice': s['numeroPolice'] ?? '', 'carteExpiration': s['carteExpiration'] ?? ''}));
                  }
                  if (complementaireChange) {
                    final champs2 = {
                      'numeroPolice': _ouNul(s['numeroPolice2']),
                      'matricule': _ouNul(s['matricule2']),
                      'debut': _ouNul(s['couvertureDebut2']),
                      'carteExpiration': _ouNul(s['carteExpiration2']),
                    };
                    annulers.add(cou.mettreAJour(c2['id'], {
                      ...champs2,
                      'modifiePar': acteur(c).nom,
                      'modifieLe': c.aujourdhui.toIso8601String(),
                      ...correction(c2, champs2),
                    }));
                  }
                  if (principaleChange || complementaireChange) {
                    // RG-12 (10/12/2026) : l'ANCIENNE et la NOUVELLE valeur de la carte, au journal.
                    c.magasin.journaliser('Correction d’une couverture', 'M9', 'Couverture', '${p['code'] ?? p['id']}', {
                      'numeroPolice': p['numeroPolice'],
                      'carteExpiration': p['carteExpiration'],
                      'matricule': c1?['matricule'],
                      'debut': c1?['debut'],
                    }, {
                      'numeroPolice': s['numeroPolice'],
                      'carteExpiration': s['carteExpiration'],
                      'matricule': s['matricule'],
                      'debut': s['couvertureDebut'],
                      'principale': principaleChange,
                      'complémentaire': complementaireChange,
                      'par': acteur(c).nom
                    });
                  }
                  for (final x in nouvelles) {
                    annulers.add(cou.inserer(x, prefixe: 'COU').annuler);
                  }
                  fermer();
                  if (annulers.isNotEmpty) apres?.call(p, '${s['couvertureDebut'] ?? c1?['debut'] ?? ''}');
                  ToastsSigh.afficher(ctx, annulers.isEmpty ? 'Aucune modification.' : 'Couverture modifiée.',
                      type: annulers.isEmpty ? TypeToast.info : TypeToast.succes,
                      annuler: annulers.isEmpty
                          ? null
                          : () {
                              for (final a in annulers.reversed) {
                                a();
                              }
                            });
                }),
          ]);
}

/// ARCHIVER la couverture en cours (RG-14 : jamais de suppression physique ; l'archive se restaure depuis la Corbeille). Le dossier redevient non assuré : facturation intégrale.
/// Une couverture qui a déjà servi à une facture ne s'archive pas (refus nommé). Écriture : appelée seulement si `droit.editer` (gérer les couvertures est le geste d'écriture de
/// l'écran : l'accueil et la caisse ajoutent, modifient et archivent, Direction, 08/12/2026).
Future<void> archiverCouverture(BuildContext ctx, Fiche p) async {
  final c = ContexteEcran.of(ctx);
  final r = refusCouvertureFacturee(c, p);
  if (r != null) {
    ToastsSigh.afficher(ctx, '${r.code} : ${r.motif}', type: TypeToast.erreur, detail: r.geste, duree: const Duration(seconds: 12));
    return;
  }
  final ok = await confirmerSigh(ctx,
      titre: 'Archiver la couverture ?',
      message:
          'La couverture de ${p['nom']} ${p['prenom']} (${p['assureurNom'] ?? p['assureur']}) est archivée, rien n’est effacé : elle se restaure depuis la Corbeille. Le dossier redevient non assuré : la facturation est intégrale au patient jusqu’à l’ajout d’une nouvelle couverture.',
      libelleOk: 'Archiver',
      dangereux: true);
  if (!ok || !ctx.mounted) return;
  final cou = c.magasin.collection('couverturesAssurance');
  final annulers = <VoidCallback>[];
  final enCours = [for (final rang in const [1, 2]) assCouvertureEnCours(p['id'], cou.actives, rang: rang)].whereType<Fiche>().toList();
  if (enCours.isEmpty) {
    // La couverture ne vivait que sur la fiche du dossier : sa trace entre à l'historique, puis s'archive (rien n'est perdu).
    final ins = cou.inserer({
      'patientId': p['id'],
      'patientCode': p['code'],
      'patient': '${p['nom']} ${p['prenom']}',
      'assureur': p['assureur'],
      'assureurNom': p['assureurNom'] ?? _nomCompagnie(c, p['assureur']),
      'numeroPolice': _ouNul(p['numeroPolice']),
      'carteExpiration': _ouNul(p['carteExpiration']),
      'souscripteurId': _ouNul(p['souscripteurId']),
      'debut': null,
      'fin': null,
      'motif': 'Couverture reprise du dossier, archivée à « Assurés et cartes »',
      'creePar': acteur(c).nom,
      'creeLe': c.aujourdhui.toIso8601String(),
    }, prefixe: 'COU');
    annulers.add(ins.annuler);
    enCours.add(ins.fiche);
  }
  for (final x in enCours) {
    annulers.add(cou.archiver(x['id']));
  }
  annulers.add(c.magasin.collection('patients').mettreAJour(p['id'], {'assureur': null, 'assureurNom': null, 'numeroPolice': null, 'carteExpiration': null}));
  if (!ctx.mounted) return;
  ToastsSigh.afficher(ctx, 'Couverture archivée : ${p['nom']} ${p['prenom']} n’est plus assuré(e).',
      type: TypeToast.succes, annuler: () {
    for (final a in annulers.reversed) {
      a();
    }
  });
}
