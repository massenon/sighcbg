import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'cs_tarifs_consultation.dart';

/// LE TARIF D'UN RENDEZ-VOUS, D'UN PASSAGE OU D'UNE INTERVENTION À DOMICILE (Direction, 06/12/2026) : il ne se SAISIT plus, il se CHOISIT parmi les types de consultation du
/// référentiel tarifaire (les mêmes que « Nouvelle consultation » : `typesConsultation`, prix du moteur des prix à la date de la venue). Aucun prix n'est écrit ici ni proposé
/// par défaut ; un type sans prix en vigueur n'est pas offert (il se tarife à « Tarifs de consultation », par qui en a le droit — le geste réservé existant, tracé).
/// Le montant porté par la fiche est une PRÉVISION : la facture se compose toujours par le circuit de caisse, au prix du référentiel à sa date.

const champTarifTypeAg = 'tarifType';

String _jour(ContexteEcran c, Object? date) {
  final d = agDate(date)?.toLocal();
  return TarifsPoste.jour(d ?? c.aujourdhui);
}

/// Le champ « Tarif » : une sélection, jamais une saisie. Les types sans prix en vigueur aujourd'hui sont absents.
ChampDef champTarifAg(ContexteEcran c, {String libelle = 'Tarif (référentiel tarifaire)'}) {
  final m = c.magasin;
  final jour = TarifsPoste.jour(c.aujourdhui);
  return ChampDef(
      nom: champTarifTypeAg,
      libelle: libelle,
      type: TypeChamp.select,
      aide: 'Le prix est celui du référentiel tarifaire en vigueur : il se choisit, il ne se saisit pas. Il se modifie à l’écran « Tarifs de consultation ».',
      options: [
        const OptionChamp('', '— À préciser —'),
        for (final t in typesConsultation(m))
          if (prixDuType(m, t, jour).na case final num na) OptionChamp(t.valeur, '${t.libelle} — ${money(na)}'),
      ]);
}

/// Pose sur la saisie le prix du référentiel du type choisi, à la date de la venue. Sans type choisi : la fiche existante garde son tarif (une pièce ne se réécrit pas),
/// une fiche neuve n'en porte aucun (« à valider », jamais zéro).
Fiche avecTarifAg(ContexteEcran c, Fiche v, [Fiche? record]) {
  final t = agVrai(v[champTarifTypeAg]) ? typeConsultationDe(c.magasin, v[champTarifTypeAg]) : null;
  if (t == null) return {...v, 'tarif': record?['tarif']};
  final prix = prixDuType(c.magasin, t, _jour(c, v['date']));
  return {...v, 'tarif': prix.na, 'tarifLibelle': t.libelle, 'tarifCode': t.codePrix};
}

/// Le tarif d'une fiche tel qu'il se lit : le montant, ou « à valider » quand aucun prix du référentiel n'a été choisi.
String texteTarifAg(Fiche r) => r['tarif'] is num ? money(r['tarif']) : 'À valider — aucun prix du référentiel choisi';
