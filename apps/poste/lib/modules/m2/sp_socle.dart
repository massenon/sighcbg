import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'cs_commun.dart' show CsNav;
import 'sp_commun.dart' show patientParCode;

/// LE SOCLE COMMUN DES POSTES DE SPÉCIALITÉ (Spécification Spécialités, Direction, 08/12/2026) : UN composant, réutilisé par chaque poste (consultation générique de toute
/// fiche, visites de médecine du travail) :
///  * l'ALERTE CLINIQUE du dossier (allergies, maladies chroniques, groupe sanguin) — la même lecture que le bandeau de la fiche patient (`patBandeau`), sous les mêmes droits
///    de lecture des données sensibles ; ce n'est PAS un nouveau bandeau d'information ;
///  * le RAPPEL DES CONSTANTES relevées à l'accueil ;
///  * l'état du COMPTE RENDU (à valider / validé, verrouillé) ;
///  * les ONGLETS de prescription intégrés : Ordonnance, Laboratoire, Imagerie, Soins — les écrans de prescription EXISTANTS (un seul circuit vers la caisse, la pharmacie et le
///    laboratoire), avec retour au poste. Une commande que le profil n'ouvre pas est ABSENTE.

/// L'alerte clinique du dossier du patient : allergies, maladies chroniques, groupe sanguin, lus du dossier (`patBandeau`) ; ce que le profil ne peut pas lire est remplacé
/// par la mention réservée. Un dossier sans rien à signaler le DIT.
Widget alerteCliniqueSpec(ContexteEcran c, Fiche? patient) {
  if (patient == null) {
    return const NoteSigh('Dossier du patient introuvable au répertoire : allergies et antécédents non lus.',
        key: Key('spec:alerte-clinique'), ton: TonSigh.attention, icone: LucideIcons.triangleAlert);
  }
  final a = AccesSensible.de(c);
  final b = patBandeau(patient);
  final morceaux = <String>[
    if (!a.peut('allergies_traitements'))
      'Allergies : information réservée'
    else
      b.allergies.isEmpty ? 'Aucune allergie connue' : 'ALLERGIES : ${b.allergies.join(', ')}',
    if (!a.peut('antecedents'))
      'Antécédents : information réservée'
    else
      b.chroniques.isEmpty ? 'Aucune maladie chronique déclarée' : 'Maladies chroniques : ${b.chroniques.join(', ')}',
    if (a.peut('groupe_serologies')) 'Groupe sanguin : ${b.groupeSanguin ?? 'non renseigné'}',
  ];
  final alerte = a.peut('allergies_traitements') && b.allergies.isNotEmpty || a.peut('antecedents') && b.chroniques.isNotEmpty;
  return Semantics(
      container: true,
      label: 'Alerte clinique du patient',
      child: NoteSigh(morceaux.join('  ·  '), key: const Key('spec:alerte-clinique'), ton: alerte ? TonSigh.danger : TonSigh.neutre, icone: LucideIcons.triangleAlert));
}

/// L'état du compte rendu, en petit, à côté du reste : « à valider » ou « validé le … par … (verrouillé) ».
Widget statutCrSpec(Fiche consultation) {
  final valide = specCrValide(consultation);
  final le = '${consultation['valideLe'] ?? ''}';
  final d = DateTime.tryParse(le);
  return Text(
      valide
          ? 'Compte rendu validé${d == null ? '' : ' le ${dateFR(d.toLocal())}'}${'${consultation['validePar'] ?? ''}'.isEmpty ? '' : ' par ${consultation['validePar']}'} — verrouillé.'
          : 'Compte rendu à valider : il se complète, puis se verrouille à la validation.',
      key: const Key('spec:statut-cr'),
      style: TextStyle(color: valide ? JetonsShell.slate500 : JetonsShell.slate700, fontSize: 12, height: 16 / 12));
}

/// LES ONGLETS DE PRESCRIPTION intégrés au poste : ordonnance, laboratoire, imagerie, soins (écrans existants) ; [retour] : l'écran du poste où l'on revient.
List<Widget> prescrireSpec(BuildContext ecran, ContexteEcran c, {required String retour, String? patientCode}) {
  final liens = [
    ('m2-ordonnance-nouvelle', 'Ordonnance', LucideIcons.pill),
    ('m5-demandes', 'Laboratoire', LucideIcons.flaskConical),
    ('m2-imagerie-demandes', 'Imagerie', LucideIcons.scanLine),
    ('m2-prescriptions', 'Soins', LucideIcons.syringe),
  ];
  final ouverts = [for (final l in liens) if (c.droit.editer && (c.ouvre?.call(l.$1) ?? true)) l];
  if (ouverts.isEmpty) return const [];
  return [
    const SizedBox(height: 12),
    CarteSigh(
        key: const Key('spec:prescrire'),
        titre: 'Prescrire',
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final l in ouverts)
            BoutonSigh(
                key: Key('spec:prescrire:${l.$1}'),
                libelle: l.$2,
                icone: l.$3,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () {
                  CsNav.retour = retour;
                  if (l.$1 == 'm2-ordonnance-nouvelle') CsNav.patientCode = patientCode;
                  Navigator.of(ecran).maybePop();
                  c.aller(l.$1);
                }),
        ])),
  ];
}

/// LE SOCLE, assemblé : alerte clinique, constantes de l'accueil, état du compte rendu, puis les onglets de prescription. [constantes] : le texte des dernières constantes
/// (null : aucun relevé, ce qui se dit).
List<Widget> socleCliniqueSpec(BuildContext ecran, ContexteEcran c, {required Fiche consultation, required String retour, String? constantes}) => [
      alerteCliniqueSpec(c, patientParCode(c.magasin, consultation['patientCode'])),
      const SizedBox(height: 8),
      NoteSigh(constantes == null ? 'Aucune constante relevée à l’accueil pour ce patient.' : 'Constantes de l’accueil — $constantes',
          key: const Key('spec:constantes'), ton: TonSigh.neutre, icone: LucideIcons.activity),
      const SizedBox(height: 8),
      statutCrSpec(consultation),
      ...prescrireSpec(ecran, c, retour: retour, patientCode: consultation['patientCode'] == null ? null : '${consultation['patientCode']}'),
    ];
