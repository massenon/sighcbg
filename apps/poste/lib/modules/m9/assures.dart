import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../documents/panneau_scan.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'assures_couverture.dart';
import 'assures_regularisation.dart';
import 'grille_assure.dart' show GrilleApplicableCaisse, confirmerGrilleAssure;
import 'commun.dart';

/// Le geste « Changer d'assurance » (Direction, 06/12/2026 ; nommé « Mettre à jour la couverture » jusque-là) : la couverture en cours n'est PAS écrasée, elle est close à la veille de la date d'effet et reste
/// lisible sur les factures déjà émises. Même mécanisme que la grille des primes et les plages par lot de réactif.
/// [documents] : les pièces numérisées du dossier (carte d'assurance, pièce d'identité) que le profil peut lire ; l'une d'elles peut être JOINTE à la nouvelle couverture.
List<ChampDef> champsCouverture(Fiche p, List<Fiche> assureurs, {List<Fiche> documents = const []}) => [
      // LA DOUBLE ASSURANCE (06/12/2026) : le geste vise l'assurance principale ou la complémentaire ; chacune a son historique.
      const ChampDef(
          nom: 'rang',
          libelle: 'Couverture concernée',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          options: [OptionChamp('1', 'Assurance principale (rang 1)'), OptionChamp('2', 'Assurance complémentaire (rang 2)')],
          aide: 'La complémentaire se calcule sur le ticket modérateur laissé par la principale ; elle donne lieu à une facture liée.'),
      const ChampDef(
          nom: 'dateEffet',
          libelle: 'Date d’effet du changement',
          type: TypeChamp.date,
          requis: true,
          aide: 'La couverture précédente est close la veille de cette date.'),
      ChampDef(
          nom: 'motif',
          libelle: 'Motif du changement',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.demi, // Sur une rangée (Direction, 01/12/2026).
          options: [for (final m in ListesReference.valeurs('listes.m9.motifsChangementCouverture')) OptionChamp(m)]),
      // Comment la couverture qui s'achève se termine : dit sur l'historique, jamais déduit.
      if (p['assureur'] != null && '${p['assureur']}'.isNotEmpty)
        ChampDef(
            nom: 'statutCloture',
            libelle: 'La couverture actuelle est',
            type: TypeChamp.select,
            requis: true,
            col: ColChamp.plein,
            options: [for (final s in assStatutsCloture.entries) OptionChamp(s.key, s.value)],
            aide: 'Clôturée : le contrat a pris fin normalement. Expirée : la carte n’a pas été renouvelée. Résiliée : le contrat a été rompu avant son terme.'),
      const ChampDef.section('Nouvelle couverture'),
      ChampDef(
          nom: 'assureur',
          libelle: 'Compagnie',
          type: TypeChamp.select,
          col: ColChamp.plein,
          options: [
            const OptionChamp('', '— Aucune : patient non assuré —'),
            for (final a in assureurs)
              OptionChamp('${a['code']}', '${a['code']} — ${a['nom']}')
          ]),
      const ChampDef(nom: 'numeroPolice', libelle: 'Numéro de police'),
      const ChampDef(nom: 'matricule', libelle: 'Matricule de l’assuré'),
      ChampDef(
          nom: 'categorieAssurance',
          libelle: 'Catégorie',
          type: TypeChamp.select,
          options: [
            for (final x in assCategoriesAssurance) OptionChamp(x.$1, x.$2)
          ]),
      const ChampDef(
          nom: 'tauxPriseEnCharge',
          libelle: 'Taux de prise en charge (%)',
          type: TypeChamp.nombre),
      const ChampDef(
          nom: 'carteExpiration',
          libelle: 'Expiration de la nouvelle carte',
          type: TypeChamp.date),
      // LA PIÈCE JOINTE (carte, attestation de prise en charge) : une pièce déjà numérisée au dossier du patient, rattachée à la couverture. Aucune pièce numérisée : le champ est absent.
      if (documents.isNotEmpty)
        ChampDef(
            nom: 'documentId',
            libelle: 'Pièce jointe (carte, attestation de prise en charge)',
            type: TypeChamp.select,
            col: ColChamp.plein,
            indicatif: '— Aucune pièce jointe —',
            options: [
              const OptionChamp('', '— Aucune pièce jointe —'),
              for (final d in documents) OptionChamp('${d['id']}', '${d['type'] ?? 'Document'} — ${patTitreAffiche(d)}${d['date'] != null && '${d['date']}'.isNotEmpty ? ' (${dateDe(d['date'])})' : ''}')
            ],
            aide: 'La pièce se numérise d’abord à « Documents numérisés » du dossier patient ; elle se rattache ensuite ici.'),
    ];

/// Les pièces numérisées du dossier qui peuvent être jointes à une couverture : celles de la zone d'accueil (carte d'assurance, pièce d'identité) que le profil a le droit de lire.
List<Fiche> documentsCouverture(ContexteEcran c, Fiche p) {
  final acces = AccesSensible.de(c);
  return [
    for (final d in actives(c, 'documentsPatient'))
      if (d['patientId'] == p['id'] && docZoneDuType(d['type']) == 1 && docPeutLire(acces.peut, d['type'])) d
  ];
}

/// Applique le résultat de `assChangerCouverture` aux collections : la reprise du dossier ancien, la clôture, la nouvelle ligne, la fiche du dossier.
void appliquerChangement(ContexteEcran c, Fiche p, AssChangement r) {
  final cou = c.magasin.collection('couverturesAssurance');
  if (r.reprise != null) cou.inserer(r.reprise!, prefixe: 'COU');
  final f = r.fermer;
  // La clôture porte sa trace : date de fin, statut, motif du changement, auteur et instant (rien d'autre de la couverture close n'est touché).
  if (f != null && f.id != null) cou.mettreAJour(f.id, r.cloture ?? {'fin': f.fin});
  cou.inserer(r.nouvelle!, prefixe: 'COU');
  // La fiche du dossier ne reflète que l'assurance principale : un changement de complémentaire n'y écrit rien.
  if (r.majPatient!.isNotEmpty) c.magasin.collection('patients').mettreAJour(p['id'], r.majPatient!);
}

/// La modale de mise à jour de la couverture (écriture : appelée seulement si `droit.editer`).
/// [apres] (10/12/2026) : appelé après le changement, avec sa date d'effet : les factures déjà émises depuis se régularisent.
void majCouverture(BuildContext ctx, Fiche p, {void Function(Fiche patient, String depuis)? apres}) {
  final c = ContexteEcran.of(ctx);
  final assureurs = actives(c, 'assureurs');
  final documents = documentsCouverture(c, p);
  final ctl = ControleurFormulaire(champsCouverture(p, assureurs, documents: documents), {
    'dateEffet': iso(c.aujourdhui),
    'rang': '1',
    'statutCloture': assStatutsCloture.keys.first,
    'matricule': '',
    'documentId': '',
    'assureur': p['assureur'] ?? '',
    'numeroPolice': p['numeroPolice'] ?? '',
    'categorieAssurance': p['categorieAssurance'] ?? 'entreprise',
    'tauxPriseEnCharge': '${p['tauxPriseEnCharge'] ?? 0}',
    'carteExpiration': p['carteExpiration'] ?? '',
  });
  afficherModale<void>(ctx,
      titre: 'Changer d’assurance',
      sousTitre: '${p['nom']} ${p['prenom']} — ${p['code']}',
      taille: TailleModale.lg,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const NoteSigh(
            'La couverture actuelle n’est pas écrasée : elle est close à la veille de la date d’effet, avec son statut, le motif, l’auteur et la date du changement, et reste lisible sur les factures déjà émises. Chaque facture garde la couverture en vigueur à la date du soin.',
            icone: LucideIcons.history),
        const SizedBox(height: 12),
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(
                libelle: 'Annuler',
                variante: VarianteBouton.secondaire,
                onPressed: fermer),
            BoutonSigh(
                libelle: 'Enregistrer le changement',
                icone: LucideIcons.save,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) {
                    ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.',
                        type: TypeToast.erreur);
                    return;
                  }
                  final code = '${v['assureur'] ?? ''}';
                  final comp = assureurs.where((a) => a['code'] == code).firstOrNull;
                  final hist = actives(c, 'couverturesAssurance')
                      .where((x) => x['patientId'] == p['id'])
                      .toList();
                  final r = assChangerCouverture(
                      p,
                      hist,
                      {
                        'dateEffet': v['dateEffet'],
                        'motif': v['motif'],
                        'assureur': code.isEmpty ? null : code,
                        'assureurNom': comp?['nom'],
                        'numeroPolice': v['numeroPolice'],
                        'categorieAssurance': v['categorieAssurance'],
                        'tauxPriseEnCharge': v['tauxPriseEnCharge'],
                        'carteExpiration': v['carteExpiration'],
                        'souscripteurId': p['souscripteurId'],
                        'statutCloture': v['statutCloture'],
                        'matricule': v['matricule'],
                        'rang': '${v['rang']}' == '2' ? 2 : 1,
                      },
                      c.aujourdhui,
                      // RG-12 : la clôture et l'ouverture portent leur auteur et leur instant.
                      auteur: acteur(c).nom);
                  if (!r.ok) {
                    ToastsSigh.afficher(ctx, r.motif!, type: TypeToast.erreur);
                    return;
                  }
                  // La pièce jointe choisie est FIGÉE sur la nouvelle couverture (son identifiant et son titre) : la couverture garde la preuve sous laquelle elle a été ouverte.
                  final doc = documents.where((d) => '${d['id']}' == '${v['documentId'] ?? ''}').firstOrNull;
                  if (doc != null) {
                    r.nouvelle!['documentId'] = doc['id'];
                    r.nouvelle!['documentTitre'] = '${doc['type'] ?? 'Document'} — ${patTitreAffiche(doc)}';
                  }
                  appliquerChangement(c, p, r);
                  // RG-12 (10/12/2026) : l'ancienne et la nouvelle carte au journal.
                  c.magasin.journaliser('Changement d’assurance', 'M9', 'Couverture', '${p['code'] ?? p['id']}',
                      {'assureur': p['assureur'], 'numeroPolice': p['numeroPolice'], 'carteExpiration': p['carteExpiration']},
                      {'assureur': code, 'numeroPolice': v['numeroPolice'], 'carteExpiration': v['carteExpiration'], 'dateEffet': v['dateEffet'], 'par': acteur(c).nom});
                  fermer();
                  apres?.call(p, '${v['dateEffet'] ?? ''}');
                  ToastsSigh.afficher(ctx,
                      'Assurance changée — l’historique conserve la précédente.',
                      type: TypeToast.succes);
                  // LES AYANTS DROIT (Direction, 06/12/2026) : le changement de compagnie du parent leur est PROPOSÉ, à la même date ; rien ne se fait sans confirmation.
                  if ('${v['rang']}' != '2') {
                    proposerChangementAyantsDroit(ctx, c, p, {
                      'dateEffet': v['dateEffet'],
                      'motif': v['motif'],
                      'assureur': code.isEmpty ? null : code,
                      'assureurNom': comp?['nom'],
                      'numeroPolice': v['numeroPolice'],
                      'categorieAssurance': v['categorieAssurance'],
                      'tauxPriseEnCharge': v['tauxPriseEnCharge'],
                      'carteExpiration': v['carteExpiration'],
                      'souscripteurId': p['souscripteurId'],
                      'statutCloture': v['statutCloture'],
                    });
                  }
                }),
          ]);
}

/// SUSPENDRE la couverture en cours, ou LEVER sa suspension (Direction, 06/12/2026) : la compagnie suspend la prise en charge sans que le contrat prenne fin. Rien n'est clos : la couverture
/// porte la suspension, son motif, son auteur et ses dates. Écriture : appelée seulement si `droit.editer`.
void suspendreOuLever(BuildContext ctx, Fiche p, Fiche couverture) {
  final c = ContexteEcran.of(ctx);
  final col = c.magasin.collection('couverturesAssurance');
  if (assCouvertureSuspendue(couverture)) {
    final r = assLeverSuspension(couverture, date: iso(c.aujourdhui), auteur: acteur(c).nom);
    if (r.refus != null) {
      ToastsSigh.afficher(ctx, '${r.refus!.motif} (${r.refus!.code})', type: TypeToast.erreur, detail: r.refus!.geste);
      return;
    }
    final annuler = col.mettreAJour(couverture['id'], r.donnees!);
    ToastsSigh.afficher(ctx, 'Suspension levée : la couverture de ${p['nom']} ${p['prenom']} est de nouveau en cours.', type: TypeToast.succes, annuler: annuler);
    return;
  }
  final ctl = ControleurFormulaire(const [
    ChampDef(nom: 'motifSuspension', libelle: 'Motif de la suspension', requis: true, col: ColChamp.plein, indicatif: 'ex. prime impayée par le souscripteur, litige en cours'),
  ]);
  afficherModale<void>(ctx,
      titre: 'Suspendre la couverture',
      sousTitre: '${p['nom']} ${p['prenom']} — ${couverture['assureurNom'] ?? couverture['assureur']}. Le contrat n’est pas clos : la suspension se lève quand la compagnie rétablit la prise en charge.',
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('couverture:suspendre'),
                libelle: 'Suspendre',
                icone: LucideIcons.pause,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final r = assSuspendreCouverture(couverture, motif: '${v['motifSuspension'] ?? ''}', date: iso(c.aujourdhui), auteur: acteur(c).nom);
                  if (r.refus != null) {
                    ToastsSigh.afficher(ctx, '${r.refus!.motif} (${r.refus!.code})', type: TypeToast.erreur, detail: r.refus!.geste);
                    return;
                  }
                  final annuler = col.mettreAJour(couverture['id'], r.donnees!);
                  fermer();
                  ToastsSigh.afficher(ctx, 'Couverture suspendue.', type: TypeToast.succes, annuler: annuler);
                }),
          ]);
}

/// Le changement d'assurance d'un ADHÉRENT PRINCIPAL est proposé pour ses ayants droit rattachés : leurs couvertures sont closes et rouvertes à la même date, sur la nouvelle police du
/// parent. Confirmé, chaque changement est écrit comme celui du parent (`appliquerChangement`) et journalisé ; un ayant droit dont le changement est refusé est nommé, les autres passent.
Future<void> proposerChangementAyantsDroit(BuildContext ctx, ContexteEcran c, Fiche adherent, Fiche v) async {
  final liste = assChangementsAyantsDroit(adherent, v,
      couvertures: actives(c, 'couverturesAssurance'), patients: actives(c, 'patients'), maintenant: c.aujourdhui, auteur: acteur(c).nom);
  if (liste.isEmpty || !ctx.mounted) return;
  final ok = await confirmerSigh(ctx,
      titre: 'Appliquer le changement aux ayants droit ?',
      message:
          '${liste.length} ayant(s) droit sont rattachés à la police de ${adherent['nom']} ${adherent['prenom']} : ${[for (final x in liste) '${x.patient['nom']} ${x.patient['prenom']} (${assLibelleLienParente(x.couverture['lienParente']).toLowerCase()})'].join(', ')}.\n\nLeurs couvertures seront closes et rouvertes à la même date (${dateDe(v['dateEffet'])}), sur la nouvelle police. Rien n’est écrasé.',
      libelleOk: 'Appliquer aux ayants droit');
  if (!ok || !ctx.mounted) return;
  final refuses = <String>[];
  var faits = 0;
  for (final x in liste) {
    if (!x.changement.ok) {
      refuses.add('${x.patient['nom']} ${x.patient['prenom']} : ${x.changement.motif}');
      continue;
    }
    appliquerChangement(c, x.patient, x.changement);
    faits++;
    c.magasin.journaliser('Changement d’assurance d’un ayant droit', 'M9', 'Couverture', '${x.patient['code'] ?? x.patient['id']}', {'assureur': x.couverture['assureur']},
        {'assureur': v['assureur'], 'adhérent': '${adherent['nom']} ${adherent['prenom']}', 'date d’effet': v['dateEffet']});
  }
  if (!ctx.mounted) return;
  ToastsSigh.afficher(ctx, '$faits ayant(s) droit basculé(s) sur la nouvelle police.',
      type: refuses.isEmpty ? TypeToast.succes : TypeToast.attention, detail: refuses.isEmpty ? null : 'Non appliqué : ${refuses.join(' ; ')}', duree: const Duration(seconds: 10));
}

/// RATTACHER la couverture en cours d'un patient à la police d'un ADHÉRENT PRINCIPAL (ayant droit externe : enfant, conjoint, parent à charge). Écriture : appelée seulement si `droit.editer`.
void rattacherAyantDroit(BuildContext ctx, Fiche p, Fiche couverture) {
  final c = ContexteEcran.of(ctx);
  final assures = [for (final x in assAssures(actives(c, 'patients'))) if (x['id'] != p['id']) x];
  final ctl = ControleurFormulaire([
    ChampDef(
        nom: 'adherentDossier',
        libelle: 'Adhérent principal (dossier patient)',
        type: TypeChamp.select,
        col: ColChamp.plein,
        indicatif: '— Il n’est pas patient de la clinique —',
        options: [const OptionChamp('', '— Il n’est pas patient de la clinique —'), for (final x in assures) OptionChamp('${x['id']}', '${x['nom']} ${x['prenom']} — ${x['code']} (${x['assureur']})')],
        aide: 'Le parent titulaire de la carte. Lié à son dossier, sa police et sa convention sont reprises ; un changement de son assurance sera proposé pour ses ayants droit.'),
    const ChampDef(nom: 'adherentNomLibre', libelle: 'Nom de l’adhérent (s’il n’a pas de dossier)'),
    const ChampDef(nom: 'policeAdherent', libelle: 'N° de police ou de carte de l’adhérent (s’il n’a pas de dossier)'),
    ChampDef(nom: 'lienParente', libelle: 'Lien de parenté', type: TypeChamp.select, requis: true, sansPreselection: true, options: [for (final l in assLiensParente) OptionChamp(l.$1, l.$2)]),
  ], {
    'adherentDossier': '${couverture['adherentPatientId'] ?? ''}',
    'adherentNomLibre': couverture['adherentPatientId'] == null ? '${couverture['adherentNom'] ?? ''}' : '',
    'lienParente': '${couverture['lienParente'] ?? ''}',
  });
  afficherModale<void>(ctx,
      titre: 'Ayant droit : rattacher à l’adhérent principal',
      sousTitre: '${p['nom']} ${p['prenom']} — ${p['code']}. Le dossier reste le sien ; sa couverture suit la police du parent.',
      taille: TailleModale.lg,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('ayant-droit:rattacher'),
                libelle: 'Rattacher',
                icone: LucideIcons.link,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final adherent = assures.where((x) => '${x['id']}' == '${v['adherentDossier'] ?? ''}').firstOrNull;
                  final r = assRattacherAyantDroit(couverture,
                      adherent: adherent,
                      couvertureAdherent: adherent == null ? null : assCouvertureEnCours(adherent['id'], actives(c, 'couverturesAssurance')),
                      adherentNom: '${v['adherentNomLibre'] ?? ''}',
                      lien: v['lienParente'],
                      police: v['policeAdherent'],
                      auteur: acteur(c).nom,
                      date: iso(c.aujourdhui));
                  if (r.refus != null) {
                    ToastsSigh.afficher(ctx, '${r.refus!.motif} (${r.refus!.code})', type: TypeToast.erreur, detail: r.refus!.geste);
                    return;
                  }
                  final annuler = c.magasin.collection('couverturesAssurance').mettreAJour(couverture['id'], r.donnees!);
                  // La fiche du dossier reflète la couverture principale en force : compagnie, police et souscripteur de l'adhérent.
                  if (rangCouverture(couverture) != 2) {
                    c.magasin.collection('patients').mettreAJour(p['id'], {
                      for (final k in const ['assureur', 'assureurNom', 'numeroPolice', 'souscripteurId', 'carteExpiration'])
                        if (r.donnees!.containsKey(k)) k: r.donnees![k]
                    });
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, '${p['nom']} ${p['prenom']} est ayant droit de ${r.donnees!['adherentNom']}.', type: TypeToast.succes, annuler: annuler);
                }),
          ]);
}

/// L'historique, tel qu'il se relit : la période, la compagnie, le motif.
Widget tableHistorique(ContexteEcran c, Fiche p) {
  final hist = trierPar<Fiche>(
      actives(c, 'couverturesAssurance')
          .where((x) => x['patientId'] == p['id'])
          .toList(),
      (x) => '${x['debut'] ?? '0000-00-00'}',
      descendant: true);
  if (hist.isEmpty) {
    return const NoteSigh(
        'Aucun changement enregistré : la couverture portée par le dossier vaut depuis son ouverture. L’historique commence au premier changement — il ne peut pas inventer une date d’effet que personne n’a saisie.',
        icone: LucideIcons.history);
  }
  return MiniTableauSigh(colonnes: [
    ColonneMini('Rang', (x) => '${rangCouverture(x) == 2 ? 'Complémentaire' : 'Principale'}${assEstAyantDroit(x) ? ' — ayant droit de ${x['adherentNom']} (${assLibelleLienParente(x['lienParente']).toLowerCase()})' : ''}'),
    ColonneMini('Période', (x) {
      final d = x['debut'] != null && '${x['debut']}'.isNotEmpty
          ? 'Depuis le ${dateDe(x['debut'])}'
          : 'Depuis l’ouverture du dossier';
      final f = x['fin'] != null && '${x['fin']}'.isNotEmpty
          ? ' au ${dateDe(x['fin'])}'
          : ' — en cours';
      return d + f;
    }),
    ColonneMini('Compagnie', (x) => '',
        rendu: (x) => x['assureur'] != null && '${x['assureur']}'.isNotEmpty
            ? BadgeSigh('${x['assureurNom'] ?? x['assureur']}', ton: TonSigh.navy)
            : const BadgeSigh('Non assuré', ton: TonSigh.neutre)),
    ColonneMini('Police', (x) => '${x['numeroPolice'] ?? '—'}${x['matricule'] != null && '${x['matricule']}'.isNotEmpty ? ' · matricule ${x['matricule']}' : ''}',
        rendu: (x) => monoTexte('${x['numeroPolice'] ?? '—'}${x['matricule'] != null && '${x['matricule']}'.isNotEmpty ? ' · matricule ${x['matricule']}' : ''}')),
    ColonneMini('Taux', (x) => '${x['tauxPriseEnCharge'] ?? 0} %', droite: true),
    ColonneMini('Carte jusqu’au',
        (x) => x['carteExpiration'] != null && '${x['carteExpiration']}'.isNotEmpty
            ? dateDe(x['carteExpiration'])
            : '—'),
    // Le motif de la CLÔTURE quand la couverture est close (pourquoi elle s'est achevée), sinon le motif de son ouverture.
    ColonneMini('Motif', (x) => assCouvertureSuspendue(x) ? 'Suspendue le ${dateDe(x['suspendueLe'])} : ${x['suspendueMotif'] ?? ''}' : '${x['motifCloture'] ?? x['motif'] ?? ''}'),
    ColonneMini('Tracé par', (x) {
      final qui = x['closPar'] ?? x['creePar'], quand = x['closLe'] ?? x['creeLe'];
      return qui == null ? '—' : '$qui${quand == null ? '' : ', le ${dateDe(quand)}'}';
    }),
    ColonneMini('Pièce jointe', (x) => '${x['documentTitre'] ?? '—'}'),
    ColonneMini('État', (x) => assEtatCouverture(x),
        rendu: (x) => BadgeSigh(assEtatCouverture(x), ton: x['fin'] != null && '${x['fin']}'.isNotEmpty ? TonSigh.neutre : (assCouvertureSuspendue(x) ? TonSigh.attention : TonSigh.succes))),
  ], lignes: hist);
}

/// `m9-assures` — « Assurés & cartes » : fiche assuré, validité de la carte (RG-09), changement de couverture daté, attestation.
class EcranAssures extends StatelessWidget with EcranMaquette {
  const EcranAssures({super.key});

  @override
  String get titre => 'Assurés & cartes';

  @override
  String get description =>
      'Fiche assuré : compagnie, numéro de police, catégorie de carte, taux et date d’expiration.';

  @override
  String get regle =>
      'La prise en charge n’est appliquée que si la carte est valide au moment de la facturation. À défaut, la facturation est intégrale au patient.';

  /// T13 : les changements de couverture d'un fichier (jeu RESTREINT : données de patients assurés, direct seul).
  /// « Ajouter » (Direction, 08/12/2026) : la couverture d'un dossier s'ajoute ici, plus à l'ouverture du dossier. Commande d'écriture : ABSENTE sans le droit.
  @override
  List<Widget> actionsEntete(BuildContext context) => [
        ...actionsImporter(context, 'couvertures-assurance'),
        if (ContexteEcran.of(context).droit.editer)
          BoutonSigh(key: const Key('assures:ajouter'), libelle: 'Ajouter', icone: LucideIcons.plus, onPressed: () => ajouterCouverture(context)),
      ];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: ecoute(c, [
        'assureurs',
        'patients',
        'factures',
        'couverturesAssurance'
      ]),
      builder: (context, _) {
        final assureurs = actives(c, 'assureurs');
        final rows = assAssures(actives(c, 'patients'));
        final fa = assFacturesAssurance(actives(c, 'factures'));
        final auj = c.aujourdhui;
        bool valide(Fiche p) => carteValideLe(c, p);
        final expirees = rows.where((p) => !valide(p)).toList();
        String nomCompagnie(Fiche p) =>
            '${p['assureurNom'] ?? assNomAssureur('${p['assureur']}', assureurs)}';

        void verifier(Fiche p) {
          // LA SUSPENSION (06/12/2026) : une couverture suspendue n'ouvre pas la prise en charge, même carte valide. Le plafond annuel consommé et la pièce jointe se lisent ici.
          final couverture = assCouvertureEnCours(p['id'], actives(c, 'couverturesAssurance'));
          final suspendue = couverture != null && assCouvertureSuspendue(couverture);
          final conso = assConsommationAnnuelle(p['id'], actives(c, 'factures'), auj.year);
          final ok = valide(p) && !suspendue;
          final mesF = trierPar<Fiche>(
              fa.where((f) => f['patientId'] == p['id']).toList(),
              (f) => f['date'],
              descendant: true);
          afficherTiroir<void>(context,
              titre: 'Vérification de carte',
              sousTitre: '${p['nom']} ${p['prenom']} — ${p['assureur']}',
              largeurMax: 672,
              corps: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                          color: ok
                              ? JetonsShell.success50
                              : JetonsShell.danger50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: ok
                                  ? JetonsShell.success200
                                  : JetonsShell.danger200)),
                      child: Row(children: [
                        Icon(ok ? LucideIcons.shieldCheck : LucideIcons.shieldX,
                            size: 24,
                            color: ok
                                ? JetonsShell.success700
                                : JetonsShell.danger700),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(
                                  ok
                                      ? 'Carte valide — prise en charge applicable'
                                      : (suspendue ? 'Couverture suspendue — prise en charge refusée' : 'Carte expirée — prise en charge refusée'),
                                  style: TextStyle(
                                      color: ok
                                          ? JetonsShell.success900
                                          : JetonsShell.danger900,
                                      fontSize: 14,
                                      height: 20 / 14,
                                      fontWeight: FontWeight.w600)),
                              Text(
                                  ok
                                      ? 'Taux applicable : ${p['tauxPriseEnCharge']} % — expire le ${dateDe(p['carteExpiration'])}'
                                      : (suspendue
                                          ? 'Suspendue depuis le ${dateDe(couverture['suspendueLe'])} (${couverture['suspendueMotif'] ?? ''}). Facturation intégrale au patient tant que la suspension n’est pas levée.'
                                          : 'Expirée depuis le ${dateDe(p['carteExpiration'])}. Facturation intégrale au patient.'),
                                  style: TextStyle(
                                      color: ok
                                          ? JetonsShell.success700
                                          : JetonsShell.danger700,
                                      fontSize: 12,
                                      height: 16 / 12)),
                            ])),
                      ]),
                    ),
                    const SizedBox(height: 16),
                    DescListeSigh([
                      ('Bénéficiaire', '${p['nom']} ${p['prenom']}'),
                      ('Dossier', monoTexte(p['code'])),
                      (
                        'Date de naissance',
                        p['dateNaissance'] != null &&
                                '${p['dateNaissance']}'.isNotEmpty
                            ? dateDe(p['dateNaissance'])
                            : 'Inconnue — ${ageTexte(p, auj)}'
                      ),
                      ('Sexe', p['sexe'] == 'F' ? 'Féminin' : 'Masculin'),
                      ('Compagnie', nomCompagnie(p)),
                      if (couverture != null && assEstAyantDroit(couverture))
                        ('Qualité', 'Ayant droit de ${couverture['adherentNom']}${couverture['adherentCode'] == null ? '' : ' (${couverture['adherentCode']})'} — ${assLibelleLienParente(couverture['lienParente']).toLowerCase()}'),
                      if (assAyantsDroitDe(p['id'], actives(c, 'couverturesAssurance')).isNotEmpty)
                        ('Ayants droit rattachés', '${assAyantsDroitDe(p['id'], actives(c, 'couverturesAssurance')).length} sur sa police'),
                      ('Numéro de police', p['numeroPolice']),
                      (
                        'Taux de prise en charge',
                        '${p['tauxPriseEnCharge']} %'
                      ),
                      ('Date d’expiration', dateDe(p['carteExpiration'])),
                    ]),
                    const SizedBox(height: 16),
                    CarteSigh(
                        titre: 'Historique des couvertures',
                        child: tableHistorique(c, p)),
                    const SizedBox(height: 16),
                    CarteSigh(
                        key: const Key('assure:consommation'),
                        titre: 'Plafond annuel consommé (${auj.year})',
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          DescListeSigh([('Pris en charge par l’assurance en ${auj.year}', money(conso.totalPartAssurance))]),
                          const SizedBox(height: 8),
                          MiniTableauSigh(vide: 'Aucune garantie plafonnée « par an » n’a été consommée cette année.', colonnes: [
                            ColonneMini('Garantie', (g) => '${g['libelle']}'),
                            ColonneMini('Plafond', (g) => '${m(g['plafond'])} ${assLibelleUnite(g['unitePlafond'])}', droite: true),
                            ColonneMini('Consommé', (g) => m(g['consomme']), droite: true),
                            ColonneMini('Reste', (g) => m(g['reste']), droite: true),
                            ColonneMini('État', (g) => g['atteint'] == true ? 'Plafond atteint' : 'Disponible',
                                rendu: (g) => BadgeSigh(g['atteint'] == true ? 'Plafond atteint' : 'Disponible', ton: g['atteint'] == true ? TonSigh.danger : TonSigh.succes)),
                          ], lignes: conso.garanties),
                        ])),
                    // LA PIÈCE JOINTE de la couverture en cours (carte, attestation) : son aperçu, par le panneau de scan du dossier patient (lecture seule ici, droits de la zone respectés).
                    if (couverture != null && couverture['documentId'] != null) ...[
                      const SizedBox(height: 16),
                      CarteSigh(
                          key: const Key('assure:piece-jointe'),
                          titre: 'Pièce jointe — ${couverture['documentTitre'] ?? 'document du dossier'}',
                          child: PanneauScan(famille: docFamillePatient, ficheId: couverture['documentId'], peutDeposer: false, peutRetirer: false, peutCategorie: AccesSensible.de(c).peut)),
                    ],
                    if (mesF.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      CarteSigh(
                          titre: 'Prises en charge accordées',
                          child: MiniTableauSigh(colonnes: [
                            ColonneMini('Facture', (f) => '${f['numero']}',
                                rendu: (f) => monoTexte(f['numero'])),
                            ColonneMini('Date', (f) => dateDe(f['date'])),
                            ColonneMini('Total', (f) => m(f['montantTTC']),
                                droite: true),
                            ColonneMini(
                                'Part assureur', (f) => m(f['partAssurance']),
                                droite: true),
                          ], lignes: mesF.take(10).toList())),
                    ],
                  ]),
              pied: (fermer) => [
                    if (c.droit.editer && couverture != null)
                      BoutonSigh(
                          key: const Key('assure:suspension'),
                          libelle: suspendue ? 'Lever la suspension' : 'Suspendre la couverture',
                          icone: suspendue ? LucideIcons.play : LucideIcons.pause,
                          variante: VarianteBouton.secondaire,
                          onPressed: () {
                            fermer();
                            suspendreOuLever(context, p, couverture);
                          }),
                    if (c.droit.editer && couverture != null)
                      BoutonSigh(
                          key: const Key('assure:ayant-droit'),
                          libelle: assEstAyantDroit(couverture) ? 'Modifier le rattachement' : 'Ayant droit d’un adhérent',
                          icone: LucideIcons.link,
                          variante: VarianteBouton.secondaire,
                          onPressed: () {
                            fermer();
                            rattacherAyantDroit(context, p, couverture);
                          }),
                    if (c.droit.editer)
                      BoutonSigh(
                          libelle: 'Changer d’assurance',
                          icone: LucideIcons.idCard,
                          variante: VarianteBouton.secondaire,
                          onPressed: () {
                            fermer();
                            majCouverture(context, p);
                          }),
                    BoutonSigh(
                        libelle: 'Attestation',
                        icone: LucideIcons.printer,
                        onPressed: () => attestation(context, p)),
                  ]);
        }

        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Assurés enregistrés',
                    valeur: nombre(rows.length),
                    icone: LucideIcons.idCard),
                KpiSigh(
                    libelle: 'Cartes valides',
                    valeur: nombre(rows.length - expirees.length),
                    icone: LucideIcons.shieldCheck,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Cartes expirées',
                    valeur: nombre(expirees.length),
                    indice: 'Facturation intégrale',
                    icone: LucideIcons.shieldAlert,
                    ton: TonSigh.danger),
                KpiSigh(
                    libelle: 'Taux moyen',
                    valeur: pourcent(rows.isEmpty
                        ? 0
                        : assSomme(rows, 'tauxPriseEnCharge') / rows.length),
                    icone: LucideIcons.percent,
                    ton: TonSigh.info),
              ]),
              if (expirees.isNotEmpty) ...[
                const SizedBox(height: 16),
                NoteSigh(
                    '${expirees.length} carte(s) expirée(s) — la caisse doit facturer intégralement ces patients jusqu’au renouvellement de leur carte.',
                    ton: TonSigh.danger,
                    icone: LucideIcons.shieldAlert),
              ],
              const SizedBox(height: 16),
              TableauSigh(
                titre: 'Fiches assurés',
                lignes: rows,
                taillePage: 15,
                nomExport: 'assures',
                alClicLigne: verifier,
                filtres: [
                  FiltreTableau(nom: 'assureur', libelle: 'Compagnie', options: [
                    for (final a in assureurs)
                      OptionChamp('${a['code']}', '${a['nom']}')
                  ]),
                  FiltreTableau(
                      nom: 'categorieAssurance',
                      libelle: 'Catégorie',
                      options: [
                        for (final x in assCategoriesAssurance)
                          OptionChamp(x.$1, x.$2)
                      ]),
                  FiltreTableau(
                      nom: 'validite',
                      libelle: 'Validité de la carte',
                      options: [
                        OptionChamp('valide', 'Cartes valides'),
                        OptionChamp('expiree', 'Cartes expirées'),
                        OptionChamp('suspendue', 'Couvertures suspendues')
                      ],
                      correspond: (p, v) => v == 'suspendue' ? couvertureSuspendue(c, p) : (v == 'valide' ? valide(p) : !valide(p))),
                  // Les cartes saisies à la caisse, À VÉRIFIER (10/12/2026) : le filtre que « Voir » de la notification pose.
                  FiltreTableau(
                      nom: filtreCartesAVerifier,
                      libelle: 'À vérifier',
                      options: const [OptionChamp(valeurFiltreCartesAVerifier, 'Cartes ou grilles à vérifier (saisies à la caisse)')],
                      // La grille propre de l'assuré saisie à la caisse (11/12/2026) se vérifie au même endroit, comptée par la même notification (Q4).
                      correspond: (p, v) => carteAVerifier(c.magasin, p) || assGrilleAVerifier(couvertureEnCoursDe(c.magasin, p['id']))),
                ],
                colonnes: [
                  ColonneTableau(
                      cle: 'code',
                      libelle: 'Dossier',
                      sansCoupure: true,
                      texte: (p) => '${p['code'] ?? ''}',
                      rendu: (_, p) => monoTexte(p['code'])),
                  ColonneTableau(
                      cle: 'nom',
                      libelle: 'Bénéficiaire',
                      valeur: (p) => '${p['nom']} ${p['prenom']}',
                      texte: (p) => '${p['nom']} ${p['prenom']}',
                      rendu: (_, p) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('${p['nom']} ${p['prenom']}',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: JetonsShell.slate800,
                                        fontSize: 14,
                                        height: 20 / 14,
                                        fontWeight: FontWeight.w500)),
                                Text(
                                    '${p['sexe'] == 'F' ? 'Femme' : 'Homme'} — né(e) le ${dateDe(p['dateNaissance'])}',
                                    style: const TextStyle(
                                        color: JetonsShell.slate400,
                                        fontSize: 12,
                                        height: 16 / 12)),
                              ])),
                  ColonneTableau(
                      cle: 'assureur',
                      libelle: 'Compagnie',
                      texte: nomCompagnie,
                      rendu: (_, p) =>
                          BadgeSigh('${p['assureur']}', ton: TonSigh.navy)),
                  ColonneTableau(
                      cle: 'souscripteur',
                      libelle: 'Souscripteur',
                      texte: (p) => '${p['souscripteur'] ?? ''}',
                      rendu: (_, p) => p['souscripteur'] == null ||
                              '${p['souscripteur']}'.isEmpty
                          ? const Text('non rattaché',
                              style: TextStyle(
                                  color: JetonsShell.warning600,
                                  fontSize: 12,
                                  height: 16 / 12))
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                  Text('${p['souscripteur']}',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: JetonsShell.slate700,
                                          fontSize: 14,
                                          height: 20 / 14)),
                                  Text('${p['numeroPolice'] ?? ''}',
                                      style: mono.copyWith(
                                          color: JetonsShell.slate400)),
                                ])),
                  ColonneTableau(
                      cle: 'categorieAssurance',
                      libelle: 'Catégorie',
                      texte: (p) => '${p['categorieAssurance'] ?? ''}',
                      rendu: (_, p) {
                        const mp = {
                          'entreprise': ('Entreprise', TonSigh.info),
                          'particulier': ('Particulier', TonSigh.neutre),
                          'personnel': ('Personnel', TonSigh.succes)
                        };
                        final x = mp['${p['categorieAssurance']}'];
                        return x == null
                            ? const Text('—',
                                style: TextStyle(
                                    color: JetonsShell.slate300,
                                    fontSize: 12,
                                    height: 16 / 12))
                            : BadgeSigh(x.$1, ton: x.$2);
                      }),
                  ColonneTableau(
                      cle: 'numeroPolice',
                      libelle: 'N° police',
                      sansCoupure: true,
                      texte: (p) => '${p['numeroPolice'] ?? ''}',
                      rendu: (_, p) => monoTexte(p['numeroPolice'])),
                  ColonneTableau(
                      cle: 'tauxPriseEnCharge',
                      libelle: 'Taux',
                      droite: true,
                      texte: (p) => '${p['tauxPriseEnCharge']} %',
                      rendu: (_, p) => Text('${p['tauxPriseEnCharge']} %',
                          style: const TextStyle(
                              color: JetonsShell.slate700,
                              fontSize: 14,
                              height: 20 / 14,
                              fontWeight: FontWeight.w600))),
                  ColonneTableau(
                      cle: 'carteExpiration',
                      libelle: 'Expiration',
                      sansCoupure: true,
                      texte: (p) => dateDe(p['carteExpiration'])),
                  ColonneTableau(
                      cle: 'validite',
                      libelle: 'Validité',
                      valeur: (p) => valide(p) ? 'valide' : 'expiree',
                      // INT-FIN-01 (07/12/2026) : une couverture suspendue ne vaut plus « carte valide » au moteur de la caisse ; elle se DIT « Suspendue », jamais « Expirée ».
                      texte: (p) => couvertureSuspendue(c, p) ? assLibelleSuspendue : (valide(p) ? 'Valide' : 'Expirée'),
                      rendu: (_, p) {
                        if (couvertureSuspendue(c, p)) return const BadgeSigh(assLibelleSuspendue, ton: TonSigh.attention);
                        final t =
                            assValidite(p, valide: valide(p), auj: auj);
                        return badgeValidite(t, valide(p));
                      }),
                ],
                actionsLigne: (ctx, p) => [
                  BoutonSigh(
                      libelle: 'Vérifier la carte',
                      icone: LucideIcons.scanLine,
                      taille: TailleBouton.sm,
                      variante: VarianteBouton.secondaire,
                      onPressed: () => verifier(p)),
                  // Une commande d'ÉCRITURE se déclare comme telle : refusée, elle est ABSENTE et non grisée.
                  // LA CARTE SAISIE À LA CAISSE (10/12/2026) : « Confirmer la carte » tant qu'elle porte la marque « à vérifier » ; « Régulariser les factures » propose l'avoir et
                  // la nouvelle facture des pièces émises avec une carte corrigée. ABSENTES sans le droit d'écrire.
                  if (c.droit.editer && carteAVerifier(c.magasin, p))
                    BoutonIcone(
                        key: Key('assures:confirmer:${p['id']}'),
                        icone: LucideIcons.badgeCheck,
                        libelle: 'Confirmer la carte (saisie à la caisse, à vérifier)',
                        onPressed: () => confirmerCarte(context, c, p)),
                  // LA GRILLE DE L'ASSURÉ (11/12/2026) : la grille applicable (convention, compagnie ou grille propre), sa saisie quand aucune autre grille n'existe, et la
                  // confirmation d'une grille saisie à la caisse (geste réservé `confirmer_grille_assure`, absente sans lui).
                  if (assGrilleAVerifier(couvertureEnCoursDe(c.magasin, p['id'])) && gestePeutEcran(c, gesteConfirmerGrilleAssure))
                    BoutonIcone(
                        key: Key('assures:confirmer-grille:${p['id']}'),
                        icone: LucideIcons.listChecks,
                        libelle: 'Confirmer la grille (saisie à la caisse, à vérifier)',
                        onPressed: () => confirmerGrilleAssure(context, c, p)),
                  BoutonIcone(
                      key: Key('assures:grille:${p['id']}'),
                      icone: LucideIcons.table,
                      libelle: 'Grille de l’assuré',
                      onPressed: () => afficherModale<void>(context,
                          titre: 'Grille de l’assuré',
                          sousTitre: '${p['nom'] ?? ''} ${p['prenom'] ?? ''} (${p['code'] ?? ''})',
                          taille: TailleModale.lg,
                          corps: GrilleApplicableCaisse(patient: p, depuisCaisse: false),
                          pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)])),
                  if (c.droit.editer)
                    BoutonIcone(
                        key: Key('assures:regulariser:${p['id']}'),
                        icone: LucideIcons.fileClock,
                        libelle: 'Régulariser les factures émises',
                        onPressed: () => ouvrirRegularisation(context, c, p)),
                  if (c.droit.editer)
                    BoutonIcone(
                        icone: LucideIcons.idCard,
                        libelle: 'Changer d’assurance',
                        onPressed: () => majCouverture(context, p, apres: (x, depuis) => ouvrirRegularisation(context, c, x, depuis: depuis, silencieux: true))),
                  // Le CRUD des couvertures (Direction, 08/12/2026) : « Vérifier la carte » la montre, « Modifier » corrige une saisie, « Archiver » (RG-14) la retire sans rien effacer.
                  if (c.droit.editer)
                    BoutonIcone(
                        icone: LucideIcons.pencil,
                        libelle: 'Modifier la couverture',
                        onPressed: () => modifierCouverture(context, p, apres: (x, depuis) => ouvrirRegularisation(context, c, x, depuis: depuis, silencieux: true))),
                  if (c.droit.editer)
                    BoutonIcone(
                        icone: LucideIcons.archive,
                        libelle: 'Archiver la couverture',
                        onPressed: () => archiverCouverture(context, p)),
                  BoutonIcone(
                      icone: LucideIcons.printer,
                      libelle: 'Attestation de prise en charge',
                      onPressed: () => attestation(context, p)),
                ],
              ),
            ]);
      },
    );
  }

  /// L'attestation de prise en charge (pièce A4) : la validité est lue au jour de l'édition.
  static void attestation(BuildContext ctx, Fiche p) {
    final c = ContexteEcran.of(ctx);
    final ok = carteValideLe(c, p);
    final nom = '${p['assureurNom'] ?? assNomAssureur('${p['assureur']}', actives(c, 'assureurs'))}';
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: 'Attestation de prise en charge',
            sousTitre: nom,
            cartouche: [
              ('Bénéficiaire', '${p['nom']} ${p['prenom']}'),
              ('Dossier', '${p['code']}'),
              ('Âge', ageTexte(p, c.aujourdhui)),
              ('Compagnie', nom),
              ('N° police', '${p['numeroPolice']}'),
              ('Taux', '${p['tauxPriseEnCharge']} %'),
            ],
            tableaux: [
              TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Rubrique', valeur: (r) => r['k']),
                ColonneEtat(libelle: 'Information', valeur: (r) => r['v']),
              ], lignes: [
                {'k': 'Compagnie d’assurance', 'v': nom},
                {'k': 'Numéro de police', 'v': p['numeroPolice']},
                {'k': 'Taux de prise en charge', 'v': '${p['tauxPriseEnCharge']} %'},
                {
                  'k': 'Date d’expiration de la carte',
                  'v': dateDe(p['carteExpiration'])
                },
                {
                  'k': 'Validité au ${dateFR(c.aujourdhui)}',
                  'v': ok ? 'CARTE VALIDE' : 'CARTE EXPIRÉE'
                },
              ]),
            ],
            blocs: [
              BlocTexte(
                  ok
                      ? 'La prise en charge est appliquée au taux ci-dessus pour les prestations réalisées jusqu’à la date d’expiration de la carte.'
                      : 'La carte étant expirée, aucune prise en charge ne peut être appliquée : la facturation est intégrale au patient.',
                  italique: true),
            ],
            signatures: const [Signature('Le Caissier'), signDaf]));
  }
}
