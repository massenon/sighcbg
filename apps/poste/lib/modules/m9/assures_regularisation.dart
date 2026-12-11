import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/avenant_mere_poste.dart';
import '../../donnees/emecef_poste.dart';
import '../../donnees/journal_fiscal_poste.dart';
import '../../donnees/magasin.dart';
import '../../donnees/mecef_poste.dart';
import '../../donnees/normalisation_mecef.dart' show normaliserVente;
import '../../donnees/session_caisse_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m8/commun.dart' show ecrireAvoirEmis, idAvoirSuivant, mecefEnService;

/// LA CARTE SAISIE À LA CAISSE, À VÉRIFIER, ET LA RÉGULARISATION DES FACTURES DÉJÀ ÉMISES (décision de l'utilisateur du 10/12/2026). Les règles sont au domaine
/// (`ass_regularisation.dart`) ; ici : la marque, la confirmation, la liste des pièces touchées avec leur écart, et la régularisation APRÈS confirmation explicite — un avoir (moteur
/// unique des avoirs M8) puis une nouvelle facture (moteur d'émission), pièce par pièce ou par sélection, tout journalisé (RG-12), écritures équilibrées (RG-10). Une pièce émise
/// ne se réécrit jamais : elle reçoit seulement la trace de sa régularisation, comme elle reçoit celle de ses avoirs. Une pièce reprise dans une facture mensuelle à l'assureur DÉJÀ
/// ÉMISE reçoit en plus un AVENANT automatique à cette facture mensuelle (décision de l'utilisateur du 10/12/2026, `avenant_mere_poste.dart`).

/// La couverture EN COURS du patient (rang 1), ou `null`.
Fiche? couvertureEnCoursDe(Magasin m, Object? patientId) => assCouvertureEnCours(patientId, m.collection('couverturesAssurance').actives);

/// La carte du patient porte-t-elle la marque « à vérifier par l'Assurance » ?
bool carteAVerifier(Magasin m, Fiche p) => p['couvertureAVerifier'] == true || assCarteAVerifier(couvertureEnCoursDe(m, p['id']));

/// POSE la marque « à vérifier » après un ajout ou une modification depuis la caisse (la couverture en cours et le dossier la portent), journalisée.
void marquerCarteAVerifier(ContexteEcran c, Object? patientId, String quoi) {
  final m = c.magasin;
  final p = m.collection('patients').parId(patientId);
  if (p == null) return;
  final marque = assMarqueAVerifier(par: LibellesRoles.libelle(c.role), le: c.aujourdhui.toIso8601String(), quoi: quoi);
  final c1 = couvertureEnCoursDe(m, p['id']);
  if (c1 != null) m.collection('couverturesAssurance').mettreAJour(c1['id'], marque);
  m.collection('patients').mettreAJour(p['id'], {'couvertureAVerifier': true});
  m.journaliser('Carte d’assurance à vérifier par l’Assurance', 'M9', 'Couverture', '${p['code'] ?? p['id']}', null, {'motif': marque['aVerifierMotif'], 'par': acteur(c).nom});
}

/// CONFIRMER la carte (service Assurance ou caisse, droit d'écrire) : après confirmation explicite, la marque tombe ; qui et quand restent sur la couverture et au journal.
Future<void> confirmerCarte(BuildContext ctx, ContexteEcran c, Fiche p) async {
  final ok = await confirmerSigh(ctx,
      titre: 'Confirmer la carte d’assurance',
      message: 'La carte de ${p['nom'] ?? ''} ${p['prenom'] ?? ''} (${p['code'] ?? ''}) a été vérifiée : la marque « à vérifier par l’Assurance » tombe. Une carte fausse se corrige par « Modifier la couverture » ou « Changer d’assurance ».',
      libelleOk: 'Confirmer la carte');
  if (!ok || !ctx.mounted) return;
  final m = c.magasin;
  final conf = assConfirmationCarte(par: acteur(c).nom.isEmpty ? c.utilisateur : acteur(c).nom, le: c.aujourdhui.toIso8601String());
  final c1 = couvertureEnCoursDe(m, p['id']);
  if (c1 != null) m.collection('couverturesAssurance').mettreAJour(c1['id'], conf);
  m.collection('patients').mettreAJour(p['id'], {'couvertureAVerifier': false});
  m.journaliser('Carte d’assurance confirmée', 'M9', 'Couverture', '${p['code'] ?? p['id']}', {'aVerifier': true}, {'aVerifier': false, 'par': conf['verifieePar']});
  if (ctx.mounted) ToastsSigh.afficher(ctx, 'Carte confirmée.', type: TypeToast.succes);
}

/// Les nouvelles parts d'une pièce avec la carte EN VIGUEUR (le moteur d'émission, rien de recalculé à part) : à la date du soin.
TotauxEmission nouvellesParts(Magasin m, Fiche patient, Fiche facture) => totauxEmission(
    patient: patient,
    lignes: assLignesAReemettre(facture),
    date: '${facture['date'] ?? ''}'.length >= 10 ? '${facture['date']}'.substring(0, 10) : '${facture['date'] ?? ''}',
    couvertures: m.collection('couverturesAssurance').actives,
    souscripteurs: m.collection('souscripteurs').actives,
    garanties: m.collection('garanties').actives,
    assureurs: m.collection('assureurs').actives);

/// RÉGULARISER UNE PIÈCE : la nouvelle facture se CALCULE d'abord (un refus de l'émission — bon exigé, tiers payant arrêté… — n'écrit rien), puis l'AVOIR qui annule le reste
/// de la pièce (moteur unique des avoirs, contre-passation en brouillon, MECeF selon le module), puis la NOUVELLE facture (numéro de la série, écriture du moteur d'encaissement,
/// normalisée si elle naît soldée). La pièce d'origine reçoit la trace (`regulariseePar`, `regulariseeVers`). Pièce reprise dans une facture mensuelle ÉMISE : l'AVENANT de cette
/// facture mensuelle reprend l'avoir et la nouvelle facture (`avenant`). Rend le refus nommé, ou les références écrites.
({String? refus, String? avoir, List<String> nouvelles, String? avenant}) regulariserFacture(ContexteEcran c, Fiche facture) {
  final m = c.magasin;
  final f = m.collection('factures').parId(facture['id']) ?? facture;
  final p = m.collection('patients').parId(f['patientId']);
  if (p == null) return (refus: 'PATIENT_INTROUVABLE : le dossier de la pièce est introuvable.', avoir: null, nouvelles: const <String>[], avenant: null);
  final jour = iso(c.aujourdhui);
  final ResultatEmission emission;
  try {
    emission = emettreFacture(
      patient: p,
      lignes: assLignesAReemettre(f),
      dateRepartition: '${f['date'] ?? jour}'.length >= 10 ? '${f['date']}'.substring(0, 10) : jour,
      dateFacture: jour,
      type: '${f['type'] ?? 'externe'}',
      mode: '',
      rangDebut: rangSerieFactures(prefixeSerieFacture(proforma: false, dateFacture: jour), m.collection('factures').toutes) - 1,
      reglement: 0,
      mecefActif: mecefEnService(m),
      couvertures: m.collection('couverturesAssurance').actives,
      souscripteurs: m.collection('souscripteurs').actives,
      garanties: m.collection('garanties').actives,
      assureurs: m.collection('assureurs').actives,
      bonPriseEnCharge: '${f['bonPriseEnCharge'] ?? ''}',
    );
  } on RefusEmission catch (e) {
    return (refus: '${e.code} : ${e.motif}${e.geste == null ? '' : ' ${e.geste}'}', avoir: null, nouvelles: const <String>[], avenant: null);
  }
  final reste = nombreOuZero(f['montantTTC']) - nombreOuZero(f['montantAvoirs']);
  final idAvoir = idAvoirSuivant(m);
  final AvoirEmis r;
  try {
    r = emettreAvoir(
      facture: f,
      idAvoir: idAvoir,
      lignes: [
        {'designation': 'Régularisation — carte d’assurance corrigée (${f['numero']})', 'montant': reste}
      ],
      motif: 'Régularisation : carte d’assurance corrigée',
      remboursement: 'creance',
      observations: 'Pièce remplacée par une nouvelle facture aux parts de la carte corrigée.',
      jour: jour,
      utilisateur: acteur(c).nom,
      origine: 'regularisation',
      mecefActif: mecefEnService(m),
      facturesMere: m.collection('facturesMere').actives,
      avoirs: m.collection('avoirs').actives,
      compteProduit: SessionCaissePoste.comptes(m, c.aujourdhui).produitAvoir,
      compteCreance: SessionCaissePoste.comptes(m, c.aujourdhui).creditPatient,
      // AVENANT AUTOMATIQUE (10/12/2026) : une pièce reprise dans une facture mensuelle émise n'est plus refusée ; l'avenant reprend l'avoir ci-dessous.
      avenantAutomatique: true,
    );
  } on RefusAvoir catch (e) {
    return (refus: '${e.code ?? 'AVOIR_REFUSE'} : ${e.motif}', avoir: null, nouvelles: const <String>[], avenant: null);
  }
  ecrireAvoirEmis(m, f, r, idAvoir);
  if (r.avoir['statutMecef'] == 'en_attente') {
    if (modeMecefDuPoste(m, c.aujourdhui) == 'emecef') {
      unawaited(transmettreAvoirEmecef(m, idAvoir, maintenant: c.aujourdhui));
    } else {
      final ad = adaptateurDuPoste(m, c.aujourdhui);
      journaliserEvenementFiscal(m,
          type: jfAvoir, facture: '${r.avoir['reference']}', resultat: 'en attente : ${ad.refus?.code ?? 'appareil'}', detail: 'Avoir de régularisation de ${f['numero']}.', maintenant: c.aujourdhui);
    }
  }
  final factures = m.collection('factures');
  final nouvelles = <String>[];
  for (final piece in emission.pieces) {
    final aNormaliser = piece['mecef'] == true;
    final fiche = {...piece}
      ..remove('mecef')
      ..addAll({'statut': 'actif', 'origine': 'regularisation', 'regularisationDe': f['id'], 'regularisationDeNumero': f['numero']});
    if (f['admissionId'] != null) fiche['admissionId'] = f['admissionId'];
    final ins = factures.inserer(fiche, prefixe: 'FAC');
    nouvelles.add('${ins.fiche['numero']}');
    if (aNormaliser) normaliserVente(m, '${ins.fiche['id']}', maintenant: c.aujourdhui);
    // L'écriture du moteur d'encaissement (créance de l'assureur contre le produit ; rien de réglé à l'émission) : équilibrée, en brouillon (RG-10).
    final ecrs = m.collection('ecritures');
    for (final e in ecritureEncaissement(factures.parId(ins.fiche['id'])!, 0, jour, ecrs.actives)) {
      ecrs.inserer(e, prefixe: 'ECR');
    }
  }
  // L'AVENANT de la facture mensuelle émise qui reprenait la pièce (décision de l'utilisateur du 10/12/2026) : l'avoir et les nouvelles factures, l'écart à réclamer ou à rendre.
  final av = ecrireAvenantMere(m,
      ancienne: f,
      avoir: m.collection('avoirs').parId(idAvoir) ?? r.avoir,
      nouvelles: [for (final n in nouvelles) ...factures.actives.where((x) => '${x['numero']}' == n)],
      auteur: acteur(c).nom,
      maintenant: c.aujourdhui);
  factures.mettreAJour(f['id'], {
    'regulariseePar': r.avoir['reference'],
    'regulariseeLe': c.aujourdhui.toIso8601String(),
    'regulariseeVers': nouvelles,
    if (av.avenant != null) 'regulariseeAvenant': av.avenant!['id'],
  });
  m.journaliser('Facture régularisée (carte d’assurance corrigée)', 'M8', 'Facture', '${f['numero']}', {'partPatient': f['partPatient'], 'partAssurance': f['partAssurance']},
      {'avoir': r.avoir['reference'], 'nouvelles': nouvelles, if (av.avenant != null) 'avenant': av.avenant!['id'], if (av.refus != null) 'avenantRefuse': av.refus, 'par': acteur(c).nom});
  return (refus: null, avoir: '${r.avoir['reference']}', nouvelles: nouvelles, avenant: av.avenant == null ? null : 'avenant à ${av.avenant!['avenantDeNumero']}');
}

/// LA LISTE DES PIÈCES TOUCHÉES par la correction de la carte de [p] (depuis [depuis], la date d'effet), avec l'écart de chacune ; la régularisation se fait pièce par pièce ou par
/// sélection, APRÈS confirmation explicite. Absente sans le droit d'écrire (l'appelant ne l'offre pas).
/// [silencieux] : appelé d'office après une correction, sans pièce touchée, rien n'est dit.
Future<void> ouvrirRegularisation(BuildContext ctx, ContexteEcran c, Fiche p, {String depuis = '', bool silencieux = false}) async {
  final m = c.magasin;
  final patient = m.collection('patients').parId(p['id']) ?? p;
  final touchees = assFacturesTouchees(m.collection('factures').actives, patient['id'], depuis: depuis, facturesMere: m.collection('facturesMere').actives);
  if (touchees.isEmpty) {
    if (silencieux) return;
    ToastsSigh.afficher(ctx, 'Aucune facture émise à régulariser.', type: TypeToast.info, detail: depuis.isEmpty ? null : 'Depuis le ${dateFR(DateTime.parse(depuis))}.');
    return;
  }
  // Seules les pièces dont les PARTS CHANGENT avec la carte corrigée sont proposées (une police ou un matricule corrigé ne change rien à payer).
  final lignes = [
    for (final f in touchees)
      () {
        final t = nouvellesParts(m, patient, f);
        final e = assEcartRegularisation(ancienne: f, nouvellePartPatient: t.resteAPayer, nouvellePartAssureur: t.partAssureur + t.partComplementaire);
        return <String, Object?>{
          'id': f['id'],
          'numero': f['numero'],
          'date': f['date'],
          'ancien': '${money(e.ancienPatient)} / ${money(e.ancienAssureur)}',
          'nouveau': '${money(e.nouveauPatient)} / ${money(e.nouveauAssureur)}',
          'ecart': assEcartTexte(e, (x) => money(x)),
          'consolideeDans': f['consolideeDans'],
          'change': (e.nouveauPatient - e.ancienPatient).abs() > 0.5 || (e.nouveauAssureur - e.ancienAssureur).abs() > 0.5,
        };
      }()
  ].where((l) => l['change'] == true).toList();
  if (lignes.isEmpty) {
    if (silencieux) return;
    ToastsSigh.afficher(ctx, 'Aucune facture émise dont les parts changent avec la carte en vigueur.', type: TypeToast.info);
    return;
  }
  // AVENANT AUTOMATIQUE (10/12/2026) : une pièce reprise dans une facture mensuelle émise se choisit comme les autres.
  final choisies = <String>{for (final l in lignes) '${l['id']}'};
  await afficherModale<void>(ctx,
      titre: 'Factures émises avec l’ancienne carte',
      sousTitre: '${patient['code'] ?? ''}${depuis.isEmpty ? '' : ' — depuis le ${dateFR(DateTime.parse(depuis))}'}',
      taille: TailleModale.xl,
      corps: StatefulBuilder(
          builder: (mctx, maj) => Column(key: const Key('regularisation:liste'), crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                const NoteSigh(
                    'Une pièce émise ne se réécrit jamais : la régularisation émet un AVOIR qui l’annule, puis une NOUVELLE facture aux parts de la carte corrigée (à la date du soin). Rien n’est fait sans votre confirmation. Parts : patient / assureur.',
                    icone: LucideIcons.fileClock),
                const SizedBox(height: 8),
                for (final l in lignes)
                  Material(
                    type: MaterialType.transparency,
                    child: CheckboxListTile(
                      key: Key('regularisation:${l['id']}'),
                      value: choisies.contains('${l['id']}'),
                      onChanged: (v) => maj(() => v == true ? choisies.add('${l['id']}') : choisies.remove('${l['id']}')),
                      title: Text('${l['numero']} — ${dateFR(DateTime.parse('${l['date']}'.substring(0, 10)))} — avant ${l['ancien']}, après ${l['nouveau']}'),
                      subtitle: Text(l['consolideeDans'] != null
                          ? 'Écart : ${l['ecart']}. Reprise dans la facture mensuelle ${l['consolideeDans']}, déjà émise à la compagnie : un avenant à cette facture reprendra l’avoir et la nouvelle facture.'
                          : 'Écart : ${l['ecart']}'))),
              ])),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('regularisation:valider'),
                libelle: 'Régulariser la sélection',
                icone: LucideIcons.fileCheck,
                onPressed: () async {
                  if (choisies.isEmpty) {
                    ToastsSigh.afficher(ctx, 'Aucune pièce choisie.', type: TypeToast.erreur);
                    return;
                  }
                  final ok = await confirmerSigh(ctx,
                      titre: 'Confirmer la régularisation',
                      message: '${choisies.length} pièce(s) : pour chacune, un avoir qui l’annule puis une nouvelle facture aux bonnes parts. Ces pièces seront émises et journalisées.',
                      libelleOk: 'Régulariser');
                  if (!ok) return;
                  final faits = <String>[], refus = <String>[];
                  for (final id in [...choisies]) {
                    final f = m.collection('factures').parId(id);
                    if (f == null) continue;
                    final r = regulariserFacture(c, f);
                    if (r.refus != null) {
                      refus.add('${f['numero']} : ${r.refus}');
                    } else {
                      faits.add('${f['numero']} → avoir ${r.avoir}, ${r.nouvelles.join(', ')}${r.avenant == null ? '' : ', ${r.avenant}'}');
                    }
                  }
                  fermer();
                  if (ctx.mounted) {
                    ToastsSigh.afficher(ctx, '${faits.length} pièce(s) régularisée(s).',
                        type: refus.isEmpty ? TypeToast.succes : TypeToast.attention,
                        detail: [...faits, if (refus.isNotEmpty) 'Non régularisé : ${refus.join(' ; ')}'].join(' — '),
                        duree: const Duration(seconds: 14));
                  }
                }),
          ]);
}
