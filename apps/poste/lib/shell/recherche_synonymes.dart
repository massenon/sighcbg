import 'package:sigh_domaine/sigh_domaine.dart';

/// LA RECHERCHE ÉLARGIE (Direction, 03/12/2026) : le décideur tape « soignant » ou « urgence » et doit trouver TOUT ce qui s'y rapporte. Deux tables, déclarées UNE FOIS ici, lues par
/// `rechercheGlobale` : les synonymes d'un mot (le vocabulaire des libellés du manifeste, des types de fiche et des décisions de la Direction) et les mots-clés des écrans que la maquette
/// ne décrit pas (écrans ajoutés par le logiciel, boutons de facturation de fin de prise en charge). Rien n'est une donnée de clinique : ce sont des mots de navigation.

/// La racine d'un mot, sans accents ni casse, au pluriel, au féminin et à la dérivation près : « soignants », « soignante », « soigner » → « soign » ; « facturation », « facturer » →
/// « factur » ; « urgences » → « urgenc ». Une racine de moins de quatre lettres n'est pas coupée (« agent » reste « agent »).
String racineRecherche(String mot) {
  var m = normaliser(mot).trim();
  if (m.length > 3 && (m.endsWith('s') || m.endsWith('x'))) m = m.substring(0, m.length - 1);
  for (final suffixe in const ['ations', 'ation', 'ement', 'ment', 'ante', 'ant', 'ent', 'er', 'ee', 'e']) {
    if (m.endsWith(suffixe) && m.length - suffixe.length >= 4) return m.substring(0, m.length - suffixe.length);
  }
  return m;
}

/// Les mots d'une requête, chacun ramené à sa racine.
List<String> racinesDeRequete(String requete) =>
    [for (final m in normaliser(requete).split(RegExp(r'\s+'))) if (m.isNotEmpty) racineRecherche(m)];

/// Les MOTS VIDES d'une phrase de recherche (« Ouvrir un dossier patient », « Nouveau patient ») : articles, prépositions et verbes de commande, ignorés ; la correspondance se fait sur les mots restants.
/// Une requête faite UNIQUEMENT de mots vides est gardée telle quelle (elle ne se vide jamais).
const Set<String> motsVidesRecherche = {
  'un', 'une', 'le', 'la', 'les', 'l', 'de', 'des', 'du', 'd', 'au', 'aux', 'et', 'en', 'sur', 'pour', 'a', 'ce', 'cet', 'cette', 'mon', 'ma', 'mes',
  'ouvrir', 'ouvre', 'creer', 'cree', 'ajouter', 'ajoute', 'nouveau', 'nouvelle', 'nouveaux', 'nouvelles', 'voir', 'afficher', 'aller', 'acceder', 'faire',
};

/// La requête privée de ses mots vides (apostrophes comprises : « d'un » → « d », « un »). Sans mot restant, la requête d'origine.
String requeteSansMotsVides(String requete) {
  final mots = [for (final m in normaliser(requete).split(RegExp(r"[\s'’]+"))) if (m.isNotEmpty) m];
  final utiles = [for (final m in mots) if (!motsVidesRecherche.contains(m)) m];
  if (utiles.isEmpty || utiles.length == mots.length) return requete;
  return utiles.join(' ');
}

/// Tous les mots (racines) de la requête figurent dans le texte, dans n'importe quel ordre.
bool correspondElargi(Object? botte, String requete) {
  final texte = normaliser(botte);
  final mots = racinesDeRequete(requete);
  return mots.isNotEmpty && mots.every(texte.contains);
}

/// Les SYNONYMES : un mot cherché → d'autres mots (ou courtes expressions) qui le désignent dans le logiciel. Clé et valeurs s'écrivent naturellement ; la comparaison se fait sur les racines.
/// Un synonyme ne remplace pas la requête, il s'y ajoute : les écrans trouvés par synonyme viennent APRÈS ceux que la requête trouve elle-même.
const Map<String, List<String>> synonymesRecherche = {
  // Le personnel de soins : l'écran « Prescripteurs & exécutants de soins », « Habiliter un soignant », la feuille de soins, la salle de soins.
  'soignant': ['prescripteur', 'executant', 'medecin', 'infirmier', 'habilitation', 'soin'],
  'soin': ['soignant', 'infirmier', 'prescripteur', 'salle de soins'],
  'infirmier': ['soignant', 'soin', 'aide-soignant'],
  'medecin': ['prescripteur', 'soignant', 'praticien', 'chirurgien'],
  'docteur': ['medecin', 'prescripteur'],
  'praticien': ['medecin', 'prescripteur'],
  'prescripteur': ['soignant', 'medecin', 'executant'],
  'habilitation': ['habiliter', 'soignant', 'droit'],
  // Les urgences : SONU (soins obstétricaux et néonatals d'urgence), ambulatoire, ambulance, consultations de type urgence.
  'urgence': ['sonu', 'ambulatoire', 'ambulance', 'consultation urgence', 'facturation urgence'],
  'sonu': ['urgence', 'maternite', 'accouchement'],
  'ambulatoire': ['urgence', 'consultation', 'salle de soins'],
  'ambulance': ['urgence', 'transport', 'intervention'],
  // La facturation de fin de prise en charge (consultation, urgences, ambulatoire).
  'facture': ['facturation', 'facturer', 'fin de prise en charge', 'caisse'],
  'paiement': ['reglement', 'encaissement', 'caisse'],
  'reglement': ['paiement', 'encaissement', 'caisse'],
  'caisse': ['encaissement', 'reglement', 'paiement'],
  // Les personnes et les produits.
  'patient': ['dossier', 'malade'],
  'malade': ['patient'],
  'agent': ['personnel', 'employe', 'salarie'],
  'employe': ['personnel', 'agent'],
  'salarie': ['personnel', 'agent', 'paie'],
  'personnel': ['agent', 'employe'],
  'medicament': ['produit', 'pharmacie'],
  'pharmacie': ['medicament', 'produit', 'stock'],
  'hospitalisation': ['admission', 'chambre', 'lit', 'sejour'],
  'chambre': ['lit', 'hospitalisation'],
  'maternite': ['accouchement', 'sonu', 'grossesse'],
  'accouchement': ['maternite', 'sonu'],
  'analyse': ['laboratoire', 'examen', 'resultat'],
  'labo': ['laboratoire', 'analyse', 'resultat'],
  'assurance': ['assureur', 'compagnie', 'tiers payant'],
  'son': ['sonorisation', 'annonce', 'alerte'],
  'sonorisation': ['annonce', 'son', 'alerte'],
  'sms': ['message', 'rappel'],
  'momo': ['mobile money', 'operateur'],
  'sauvegarde': ['export', 'import', 'mise a jour'],
  // La numérotation des pièces et l'identité fiscale se règlent sur le même écran (Paramètres fiscaux).
  'numerotation': ['serie', 'numero', 'fiscalite', 'ifu', 'rccm'],
  'serie': ['numerotation', 'numero', 'fiscalite'],
  'numero': ['numerotation', 'serie'],
  'fiscalite': ['ifu', 'rccm', 'numerotation', 'impot'],
  'fiscal': ['fiscalite', 'ifu', 'rccm'],
  'ifu': ['fiscalite', 'rccm'],
  'rccm': ['fiscalite', 'ifu'],
  // Le paludisme se cherche par la goutte épaisse, que le catalogue nomme « GE-DP / frottis sanguin ».
  'goutte': ['frottis', 'ge-dp', 'frottis sanguin', 'paludisme'],
  'goutte epaisse': ['frottis', 'ge-dp', 'frottis sanguin', 'paludisme'],
  'paludisme': ['goutte', 'frottis', 'ge-dp'],
};

/// Les mots-clés des ÉCRANS (identifiant → mots) qui complètent leur titre, leur module et leur description : les écrans ajoutés par le logiciel (aucune description de maquette) et les écrans
/// où se trouvent les boutons de facturation de fin de prise en charge. Un identifiant absent du manifeste est ignoré (module fermé, écran retiré).
const Map<String, String> motsClesEcrans = {
  // Facturation de fin de prise en charge : consultation, urgences, ambulatoire.
  'm2-consultations': 'facturer facturation urgence urgences consultation ambulatoire fin de prise en charge facture consultation de type urgence',
  'm2-dossiers-consultation': 'facturer facturation urgence urgences consultation ambulatoire fin de prise en charge dossier consultation de type urgence',
  'm2-dossier-consultation-nouveau': 'urgence urgences consultation ambulatoire nouveau dossier facturer',
  'm2-consultation-fiche': 'urgence urgences consultation ambulatoire facturer fin de prise en charge',
  'm2-salle-soins': 'facturer facturation urgence urgences ambulatoire soins ambulatoires fin de prise en charge salle de soins',
  'm4-soins-curatifs': 'urgence urgences sonu maternite soins curatifs',
  // Les soignants et leur habilitation.
  'm14-soignants': 'soignant soignants habiliter un soignant habilitation prescripteur executant medecin infirmier sage-femme',
  'm14-soignant-fiche': 'soignant soignants fiche du soignant habilitation prescripteur executant medecin infirmier',
  // Les écrans récents.
  'cfg-sonorisation': 'sonorisation son annonce vocale alerte sonore haut-parleur volume voix',
  'cfg-operateurs-gsm': 'operateur operateurs gsm mobile money mtn moov celtiis momo reglement sms',
  'cfg-rappels': 'rappel rappels message messages modele de message sms notification relance',
  'cfg-types-piece': 'type de piece pieces certifiantes certificat attestation justificatif identite',
  'm10-fiches-poste': 'fiche de poste fiches de poste fonction mission poste organigramme',
  'cfg-regles': 'regle regles metier versionnees tracabilite integration des documents cadrage',
  'cfg-base-portable': 'export import mise a jour sauvegarde base portable fichier chiffre',
  'm3-chambres': 'chambre chambres lit lits hospitalisation aile',
  'm12-documents-numerises': 'integration des documents documents numerises',
  'cfg-fiscalite': 'numerotation des pieces numerotation serie numero fiscalite fiscal ifu rccm identifiant fiscal registre du commerce',
  'm1-patients': 'ouvrir un dossier patient nouveau patient creer un patient enregistrer un patient dossier',
};

/// Les variantes d'une requête par synonymes : la requête où UN mot est remplacé par chacun de ses synonymes. Vide si aucun mot n'a de synonyme.
List<String> variantesParSynonymes(String requete) {
  final mots = [for (final m in normaliser(requete).split(RegExp(r'\s+'))) if (m.isNotEmpty) m];
  final table = _tableParRacine;
  final out = <String>{};
  for (var i = 0; i < mots.length; i++) {
    final syn = table[racineRecherche(mots[i])];
    if (syn != null) {
      for (final s in syn) {
        out.add([...mots.sublist(0, i), s, ...mots.sublist(i + 1)].join(' '));
      }
    }
    // Une expression de deux mots (« goutte épaisse ») se remplace d'un bloc.
    if (i + 1 < mots.length) {
      final syn2 = table['${racineRecherche(mots[i])} ${racineRecherche(mots[i + 1])}'];
      if (syn2 != null) {
        for (final s in syn2) {
          out.add([...mots.sublist(0, i), s, ...mots.sublist(i + 2)].join(' '));
        }
      }
    }
  }
  out.remove(mots.join(' '));
  return out.toList();
}

final Map<String, List<String>> _tableParRacine = {for (final e in synonymesRecherche.entries) [for (final m in e.key.split(' ')) racineRecherche(m)].join(' '): e.value};
