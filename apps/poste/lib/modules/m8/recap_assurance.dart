import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart' show Fiche;
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../sync/alerte_cartes_a_verifier.dart';
import '../m9/assures.dart' show majCouverture;
import '../m9/assures_couverture.dart' show ajouterCouverture, modifierCouverture;
import '../m9/assures_regularisation.dart' show carteAVerifier, confirmerCarte, marquerCarteAVerifier, ouvrirRegularisation;
import '../m9/grille_assure.dart' show GrilleApplicableCaisse;

/// LE RÉCAPITULATIF DE L'ASSURANCE DU PATIENT À LA CAISSE (Direction, 08/12/2026) : « Nouvelle facture » (la facture à établir en cours) et « Prescriptions à encaisser ».
///
/// Il dit la compagnie, la police, le matricule, la validité de la carte À LA DATE DU JOUR (RG-09), le taux et la convention (souscripteur), la complémentaire (rang 2), puis
/// les parts : part de l'assureur, part assuré, part NON assurée (lignes qu'aucune garantie ne couvre), part de la complémentaire, plafonds appliqués et exclusions. Les
/// commandes « Modifier la couverture » et « Changer d'assurance » ouvrent LES MODALES de « Assurés et cartes » (une seule source) ; elles n'existent qu'avec le droit
/// d'écrire de l'écran (droits de la caisse), absentes sinon. Le récapitulatif ÉCOUTE les dossiers et les couvertures : une couverture modifiée se relit aussitôt et, à
/// « Nouvelle facture », les parts se recalculent ([lignes] vient du calcul en cours). Sur une pièce déjà émise, les parts restent celles de la pièce (une pièce émise ne
/// se réécrit pas) : la correction vaut pour les pièces suivantes.
/// LA COUVERTURE SAISIE À LA CAISSE (décisions de l'utilisateur du 10/12/2026) : la couverture porte la marque « à vérifier par l'Assurance » (champ synchronisé) ; chaque poste,
/// celui de l'Assurance compris, en tire SA notification sans nom (`AlerteCartesAVerifier` : le nombre seul, « Voir » filtré), pour les rôles qui modifient « Assurés et
/// cartes » (matrice). Qui, quel dossier, quelle carte : au JOURNAL (RG-12) et sur la fiche. Une pièce déjà émise ne se réécrit pas.
void notifierCouvertureDepuisCaisse(ContexteEcran c, Object? patientId, String quoi) {
  final m = c.magasin;
  final p = m.collection('patients').parId(patientId);
  if (p == null) return;
  // LA CARTE EST « À VÉRIFIER PAR L'ASSURANCE » : la marque reste jusqu'à la confirmation (« Confirmer la carte »).
  marquerCarteAVerifier(c, p['id'], quoi);
  final c1 = assCouvertureEnCours(p['id'], m.collection('couverturesAssurance').actives);
  m.journaliser(quoi == 'ajoutee' ? 'Couverture ajoutée depuis la caisse' : 'Couverture modifiée depuis la caisse', 'M8', 'Couverture', '${p['code'] ?? p['id']}', null, {
    'par': acteur(c).nom,
    'compagnie': p['assureur'],
    'police': p['numeroPolice'] ?? c1?['numeroPolice'],
    'matricule': c1?['matricule'],
    'carteExpiration': p['carteExpiration'],
  });
  // La notification de CE poste, tout de suite (les autres postes la tirent de la couverture synchronisée).
  AlerteCartesAVerifier.de(m).verifier();
}

/// Après un ajout ou une correction depuis la caisse : la marque « à vérifier », la notification, puis la liste des factures déjà émises avec l'ancienne carte (depuis la date
/// d'effet), à régulariser après confirmation.
void _apresCorrection(BuildContext context, ContexteEcran c, Fiche p, String depuis, {String quoi = 'modifiee'}) {
  notifierCouvertureDepuisCaisse(c, p['id'], quoi);
  if (context.mounted) ouvrirRegularisation(context, c, p, silencieux: true, depuis: RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(depuis) ? depuis.substring(0, 10) : '');
}

const _unites = {'acte': 'par acte', 'jour': 'par jour', 'an': 'par an', 'sejour': 'par séjour'};

class RecapAssuranceCaisse extends StatelessWidget {
  const RecapAssuranceCaisse({super.key, required this.patientId, this.lignes = const [], this.partComplementaire = 0, this.pieceEmise = false});

  final Object? patientId;

  /// Les lignes de la répartition (montant, partAssureur, partPatient, exclu, plafond, unitePlafond, motif, designation).
  final List<Map<String, Object?>> lignes;
  final num partComplementaire;

  /// Les parts viennent d'une pièce déjà émise : elles ne se recalculent pas.
  final bool pieceEmise;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([m.collection('patients'), m.collection('couverturesAssurance'), m.collection('assureurs')]),
        builder: (context, _) {
          final p = patientId == null ? null : m.collection('patients').parId(patientId);
          if (p == null) return const SizedBox.shrink();
          final couvertures = m.collection('couverturesAssurance').actives;
          final c1 = assCouvertureEnCours(p['id'], couvertures);
          final c2 = assCouvertureEnCours(p['id'], couvertures, rang: 2);
          final assure = '${p['assureur'] ?? ''}'.isNotEmpty;
          final valide = assure && carteValide(p, couvertures, iso(c.aujourdhui));
          final exp = DateTime.tryParse('${p['carteExpiration'] ?? c1?['carteExpiration'] ?? ''}');
          String nomCompagnie(Object? code) {
            final a = m.collection('assureurs').actives.where((x) => '${x['code'] ?? x['id']}' == '$code').firstOrNull;
            return '${a?['nom'] ?? a?['libelle'] ?? code ?? ''}';
          }

          final souscripteur = m.collection('souscripteurs').actives.where((s) => '${s['id']}' == '${p['souscripteurId'] ?? c1?['souscripteurId'] ?? ''}').firstOrNull;
          num somme(bool Function(Map<String, Object?>) garde, String cle) => lignes.where(garde).fold<num>(0, (a, l) => a + nombreOuZero(l[cle]));
          final partAss = somme((_) => true, 'partAssureur');
          final partPat = somme((_) => true, 'partPatient');
          final nonAssuree = somme((l) => nombreOuZero(l['partAssureur']) <= 0, 'montant');
          final exclues = [for (final l in lignes) if (l['exclu'] == true) '${l['designation'] ?? ''}'];
          final plafonds = {
            for (final l in lignes)
              if (l['plafond'] != null && nombreOuZero(l['plafond']) > 0)
                '${money(l['plafond'])} ${_unites['${l['unitePlafond'] ?? ''}'] ?? ''}'.trim()
          };
          final infos = <(String, Object?)>[
            ('Compagnie', assure ? nomCompagnie(p['assureur']) : 'Aucune assurance'),
            if (assure) ('Police', '${p['numeroPolice'] ?? c1?['numeroPolice'] ?? '—'}'),
            if (assure) ('Matricule', '${c1?['matricule'] ?? '—'}'.trim().isEmpty ? '—' : '${c1?['matricule']}'),
            if (assure) ('Validité de la carte', '${valide ? 'Valide' : 'Non valide'} — expiration ${exp == null ? '—' : dateFR(exp)}'),
            if (assure) ('Taux / convention', '${nombre(nombreOuZero(p['tauxPriseEnCharge']))} %${souscripteur == null ? '' : ' — ${souscripteur['nom']}'}'),
            ('Complémentaire', c2 == null ? 'Aucune' : '${nomCompagnie(c2['assureur'])}${'${c2['numeroPolice'] ?? ''}'.isEmpty ? '' : ' — police ${c2['numeroPolice']}'}'),
          ];
          final parts = <(String, Object?)>[
            if (lignes.isNotEmpty) ...[
              ('Part assureur', money(partAss)),
              ('Part assuré', money(partPat - partComplementaire)),
              ('Part non assurée', nonAssuree > 0 ? money(nonAssuree) : '—'),
              if (partComplementaire > 0) ('Part complémentaire', money(partComplementaire)),
              ('Plafonds appliqués', plafonds.isEmpty ? '—' : plafonds.join(' ; ')),
              ('Exclusions', exclues.isEmpty ? '—' : exclues.join(', ')),
            ],
          ];
          return Container(
            key: const Key('caisse:recap-assurance'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(border: Border.all(color: JetonsShell.slate200), borderRadius: BorderRadius.circular(8)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(valide ? LucideIcons.shieldCheck : LucideIcons.shieldAlert, size: 16, color: valide ? JetonsShell.success600 : JetonsShell.slate500),
                const SizedBox(width: 8),
                const Expanded(child: Text('Assurance du patient', style: TextStyle(color: JetonsShell.slate800, fontSize: 14, fontWeight: FontWeight.w600))),
                // Les modales de « Assurés et cartes » : écriture, ABSENTES sans le droit d'écrire de l'écran (jamais grisées).
                if (c.droit.editer && assure)
                  BoutonSigh(
                      key: const Key('caisse:assurance-modifier'),
                      libelle: 'Modifier la couverture',
                      icone: LucideIcons.pencil,
                      taille: TailleBouton.sm,
                      variante: VarianteBouton.secondaire,
                      onPressed: () => modifierCouverture(context, p, apres: (x, depuis) => _apresCorrection(context, c, x, depuis))),
                if (c.droit.editer && assure) ...[
                  const SizedBox(width: 8),
                  BoutonSigh(
                      key: const Key('caisse:assurance-changer'),
                      libelle: 'Changer d’assurance',
                      icone: LucideIcons.idCard,
                      taille: TailleBouton.sm,
                      variante: VarianteBouton.secondaire,
                      onPressed: () => majCouverture(context, p, apres: (x, depuis) => _apresCorrection(context, c, x, depuis))),
                ],
                // AUCUNE COUVERTURE (décision de l'utilisateur du 10/12/2026) : « Ajouter une couverture » ouvre la modale de création de « Assurés et cartes » (une seule source),
                // le dossier déjà choisi ; les parts de la facture en cours se recalculent aussitôt. ABSENTE sans le droit d'écrire de la caisse.
                if (c.droit.editer && !assure)
                  BoutonSigh(
                      key: const Key('caisse:assurance-ajouter'),
                      libelle: 'Ajouter une couverture',
                      icone: LucideIcons.circlePlus,
                      taille: TailleBouton.sm,
                      variante: VarianteBouton.secondaire,
                      onPressed: () => ajouterCouverture(context, patient: p, apres: (x, depuis) => _apresCorrection(context, c, x, depuis, quoi: 'ajoutee'))),
              ]),
              // LA CARTE À VÉRIFIER (10/12/2026) : dite au ton d'attention ; « Confirmer la carte » et « Factures à régulariser » ABSENTES sans le droit d'écrire.
              if (assure && carteAVerifier(m, p)) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  const BadgeSigh('À vérifier par l’Assurance', ton: TonSigh.attention, key: Key('caisse:carte-a-verifier')),
                  if (c.droit.editer)
                    BoutonSigh(
                        key: const Key('caisse:carte-confirmer'),
                        libelle: 'Confirmer la carte',
                        icone: LucideIcons.badgeCheck,
                        taille: TailleBouton.sm,
                        variante: VarianteBouton.secondaire,
                        onPressed: () => confirmerCarte(context, c, p)),
                ]),
              ],
              if (c.droit.editer && assure) ...[
                const SizedBox(height: 6),
                Align(
                    alignment: Alignment.centerLeft,
                    child: BoutonSigh(
                        key: const Key('caisse:regulariser'),
                        libelle: 'Factures émises à régulariser',
                        icone: LucideIcons.fileClock,
                        taille: TailleBouton.sm,
                        variante: VarianteBouton.secondaire,
                        onPressed: () => ouvrirRegularisation(context, c, p))),
              ],
              const SizedBox(height: 8),
              DescListeSigh(infos),
              // LA GRILLE APPLICABLE (11/12/2026) : convention, compagnie ou grille propre de l'assuré, ses lignes, et la saisie par la caisse quand aucune autre grille n'existe.
              if (assure) GrilleApplicableCaisse(patient: p),
              if (parts.isNotEmpty) ...[
                const SizedBox(height: 8),
                DescListeSigh(parts, key: const Key('caisse:recap-parts')),
              ],
              if (pieceEmise) ...[
                const SizedBox(height: 6),
                const Text('Pièce émise : ses parts ne changent plus ; une couverture corrigée vaut pour les pièces suivantes (ou par avoir).',
                    style: TextStyle(color: JetonsShell.slate500, fontSize: 12)),
              ],
            ]),
          );
        });
  }
}
