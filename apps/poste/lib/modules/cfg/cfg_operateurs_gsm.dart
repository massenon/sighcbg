import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'cfa_commun.dart';
import 'cfa_versements.dart';

/// `cfg-operateurs-gsm` — « Opérateurs GSM (Mobile Money) » (Direction de Baguidi, 21/11/2026) : « La liste officielle des opérateurs : MTN, Moov et Celtiis sont des valeurs d'attente. Il faut
/// créer un écran. » Les opérateurs sont les MODALITÉS du type « Mobile Money » (`modalitesVersement`) : un seul type, plusieurs opérateurs. L'écran les administre (liste, création, modification,
/// archivage annulable et restauration, RG-14) et porte leur STATUT « à confirmer / confirmé » : la commande « Valider » est celle des types et des modalités, sous le même geste réservé
/// `versement_regler` (motif obligatoire, auteur, rôle et date tracés, journal RG-12). Sans ce geste, les commandes sont ABSENTES et l'écran se lit seulement.
///
/// La référence de la transaction reste SAISIE À LA MAIN au guichet (aucune lecture d'une API d'opérateur) : l'écran ne la touche pas. L'écran n'est pas dans la maquette : il est ajouté au ruban
/// (domaine « Système », rangée « Configuration clinique ») par `DonneesNavigation.adapterManifeste`, ses droits de lecture sont ceux de l'écran des natures de facture.
class EcranOperateursGsm extends StatelessWidget with EcranMaquette {
  const EcranOperateursGsm({super.key});

  @override
  String get titre => 'Opérateurs GSM (Mobile Money)';

  @override
  String get description => 'La liste des opérateurs GSM du Mobile Money, administrable : créer, modifier, archiver (annulable), restaurer, et confirmer une valeur d’attente.';

  @override
  String get regle =>
      'Un seul type « Mobile Money » ; MTN, Moov et Celtiis sont des opérateurs de ce type, pas des types. La liste est une valeur d’attente tant que la Direction ne l’a pas confirmée (commande « Valider », motif et date tracés). Au guichet, le caissier choisit l’opérateur dans cette liste ; la référence de la transaction reste saisie à la main.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection(colModalitesVersement);
    final types = c.magasin.collection(colTypesVersement);
    return ListenableBuilder(
        listenable: Listenable.merge([col, types]),
        builder: (ctx, _) {
          final mm = typesVersementEnService(types.toutes).where((t) => t.code == codeTypeMobileMoney).firstOrNull;
          bool operateur(Fiche f) => '${f['type']}' == codeTypeMobileMoney;
          final nbOperateurs = [for (final f in col.actives) if (operateur(f)) f].length;
          final aConfirmer = [for (final f in col.actives) if (operateur(f) && f['aConfirmer'] == true) f].length;
          return cfaPile([
            if (!cfaPeutRegler(c))
              const NoteSigh('Lecture seule : régler les opérateurs est le geste réservé « Régler les types et les modalités de versement » (administrateur et Direction d’origine).',
                  ton: TonSigh.info, icone: LucideIcons.lock),
            const NoteSigh(cfaNoteVersementsAConfirmer, ton: TonSigh.info, icone: LucideIcons.circleCheck),
            if (mm == null)
              const NoteSigh(
                  'Aucun type « Mobile Money » en service : le caissier ne peut pas régler par Mobile Money. Le créer ou le restaurer dans Natures de facture › Types de versement.',
                  key: Key('operateurs:sans-type'),
                  ton: TonSigh.danger,
                  icone: LucideIcons.circleAlert),
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Opérateurs en service', valeur: '$nbOperateurs', icone: LucideIcons.smartphone, ton: TonSigh.navy),
              KpiSigh(libelle: 'À confirmer', valeur: '$aConfirmer', icone: LucideIcons.triangleAlert, ton: aConfirmer > 0 ? TonSigh.attention : TonSigh.succes),
            ]),
            const SizedBox(height: 16),
            // Direction, 02/12/2026 : l'écran montre aussi les MODES de règlement de la caisse (Espèces, Mobile Money et ses opérateurs MTN, Moov, Celtiis, TPE), lus de la base.
            CarteSigh(
                key: const Key('operateurs:modes'),
                titre: 'Modes de règlement de la caisse',
                child: MiniTableauSigh(colonnes: [
                  ColonneMini('Mode', (r) => '${r['mode']}'),
                  ColonneMini('Opérateurs', (r) => '${r['operateurs']}'),
                  ColonneMini('Référence exigée', (r) => '${r['reference']}'),
                  ColonneMini('Statut', (r) => '${r['statut']}'),
                ], lignes: [
                  for (final t in typesVersementEnService(types.toutes))
                    {
                      'mode': t.libelle,
                      'operateurs': t.code == codeTypeMobileMoney
                          ? (modalitesVersementEnService(col.toutes, type: codeTypeMobileMoney).map((m) => m.libelle).join(', ').ifEmpty('Aucun opérateur'))
                          : '—',
                      'reference': t.referenceExigee ? 'Oui' : 'Non',
                      'statut': t.aConfirmer ? 'À confirmer' : 'Validé',
                    }
                ])),
            const SizedBox(height: 16),
            cfaInitialiserVersements(c, colModalitesVersement, modalitesVersementSemence()),
            CfaTableau(
              collection: colModalitesVersement,
              titre: 'Opérateurs GSM',
              entite: 'Opérateur GSM',
              libelleNouveau: 'Nouvel opérateur',
              titreCreation: 'Opérateur GSM',
              prefixeId: 'MV',
              taillePage: 20,
              triInitial: 'ordre',
              nomExport: 'operateurs-gsm',
              messageVide: 'Aucun opérateur : en créer un pour que le caissier le choisisse.',
              peutEcrire: cfaPeutRegler,
              lignes: (actives) => [for (final f in actives) if (operateur(f)) f],
              detail: (ctx2, n) => cfaDetailConfirmation(n, estType: false),
              titreDetail: (n) => '${n['libelle'] ?? n['id']}',
              sousTitreDetail: (n) => 'Opérateur GSM — ${libelleStatutConfirmation(n)}',
              actionsLigneSup: (ctx2, n) => cfaBoutonsValider(ctx2, c, n, estType: false),
              colonnes: [
                ColonneTableau(cle: 'libelle', libelle: 'Opérateur', texte: (n) => '${n['libelle'] ?? ''}', rendu: (_, n) => cfaGras('${n['libelle'] ?? ''}')),
                ...cfaColonnesEtatStatut(inactif: 'Inactif'),
                ColonneTableau(cle: 'confirmeLe', libelle: 'Confirmé le', texte: (n) => n['confirmeLe'] == null ? '—' : '${n['confirmeLe']}'.substring(0, 10).split('-').reversed.join('/')),
                ColonneTableau(cle: 'confirmePar', libelle: 'Confirmé par', texte: (n) => '${n['confirmePar'] ?? '—'}'),
                // Configuration v2 (07/12/2026) : code marchand, sous-compte de trésorerie 552x (à valider par le comptable), colonnes du relevé CSV de rapprochement.
                ColonneTableau(cle: 'codeMarchand', libelle: 'Code marchand', texte: (n) => cfaVrai(n['codeMarchand']) ? '${n['codeMarchand']}' : 'À renseigner'),
                ColonneTableau(
                    cle: 'sousCompte',
                    libelle: 'Sous-compte 552x',
                    texte: (n) => cfaVrai(n['sousCompte']) ? '${n['sousCompte']} (à valider par le comptable)' : 'À valider par le comptable'),
                ColonneTableau(
                    cle: 'colonnesCsv',
                    libelle: 'Colonnes du relevé CSV',
                    texte: (n) => cfaVrai(n['colonneDate']) || cfaVrai(n['colonneMontant']) || cfaVrai(n['colonneReference'])
                        ? 'date : ${n['colonneDate'] ?? '—'} · montant : ${n['colonneMontant'] ?? '—'} · référence : ${n['colonneReference'] ?? '—'}'
                        : 'Non correspondues'),
              ],
              champs: (e) => [
                ChampDef(
                    nom: 'libelle',
                    libelle: 'Opérateur (nom officiel)',
                    requis: true,
                    col: ColChamp.plein,
                    valider: (v, _) {
                      final t = '$v'.trim().toLowerCase();
                      final doublon = col.toutes.any((x) => operateur(x) && x['id'] != e?['id'] && '${x['libelle'] ?? ''}'.trim().toLowerCase() == t);
                      return doublon ? 'Cet opérateur existe déjà (archivé compris : le restaurer).' : null;
                    }),
                const ChampDef(nom: 'actif', libelle: 'Proposé au guichet', type: TypeChamp.case_, col: ColChamp.plein),
                const ChampDef.section('Rapprochement et comptabilité (Configuration v2)'),
                const ChampDef(nom: 'codeMarchand', libelle: 'Code marchand', aide: 'Le numéro de marchand de la clinique chez l’opérateur, tel que le relevé le porte. Vide : à renseigner.'),
                ChampDef(
                    nom: 'sousCompte',
                    libelle: 'Sous-compte de monnaie électronique (552x)',
                    aide: 'Un sous-compte de 552 par opérateur, À VALIDER PAR LE COMPTABLE (aucun numéro n’est supposé).',
                    valider: (v, _) => '${v ?? ''}'.trim().isEmpty || RegExp(r'^552\d*$').hasMatch('${v ?? ''}'.trim()) ? null : 'Un sous-compte de la classe 552 (552, 5521…).'),
                const ChampDef(nom: 'colonneDate', libelle: 'Colonne « date » du relevé CSV', aide: 'L’intitulé exact de la colonne dans le fichier de l’opérateur.'),
                const ChampDef(nom: 'colonneMontant', libelle: 'Colonne « montant » du relevé CSV'),
                const ChampDef(nom: 'colonneReference', libelle: 'Colonne « référence de transaction » du relevé CSV'),
              ],
              valeursInitiales: () => {'actif': true},
              preparer: (f) => {...f, 'actif': f['actif'] != false},
              // Direction, 01/12/2026 : un opérateur créé ici est en service aussitôt (pas « à confirmer »).
              fiche: (s, e) => {
                ...s,
                'type': codeTypeMobileMoney,
                'ordre': e?['ordre'] ?? (col.toutes.length + 1),
                if (e == null) 'aConfirmer': false,
                'source': e == null ? 'Saisi sur l’écran des opérateurs GSM.' : (e['source'] ?? 'Saisie par la Direction'),
              },
            ),
            const SizedBox(height: 16),
            cfaArchivesVersement(c, col, 'Opérateurs archivés', (f) => '${f['libelle'] ?? f['id']}', garder: operateur),
          ]);
        });
  }
}

extension _VideOu on String {
  String ifEmpty(String autre) => isEmpty ? autre : this;
}
