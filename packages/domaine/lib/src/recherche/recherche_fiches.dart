import '../format/recherche.dart';

/// Les douze sortes de FICHES que la recherche globale sait ouvrir directement (Direction, 23/11/2026 : neuf ; puis le prescripteur, l'analyse du catalogue et le compte du plan comptable) : le patient, le personnel, le fournisseur, la compagnie d'assurance,
/// la facture, le médicament ou produit, l'acte ou la prestation du catalogue tarifaire, le certificat ou l'attestation délivrée, le résultat de laboratoire.
enum TypeFiche {
  patient('patient', 'Patients', 'Patient', 'Patients', ['patient', 'patients', 'dossier', 'dossiers']),
  facture('facture', 'Factures', 'Facture', 'Factures', ['facture', 'factures']),
  fournisseur('fournisseur', 'Fournisseurs', 'Fournisseur', 'Fournisseurs', ['fournisseur', 'fournisseurs']),
  compagnie('compagnie', 'Compagnies', 'Compagnie d’assurance', 'Compagnies d’assurance', ['compagnie', 'compagnies', 'assureur', 'assureurs', 'assurance', 'assurances']),
  agent('agent', 'Personnel', 'Personnel', 'Personnel', ['personnel', 'agent', 'agents', 'employe', 'employes']),
  produit('produit', 'Médicaments', 'Médicament / produit', 'Médicaments & produits', ['medicament', 'medicaments', 'produit', 'produits']),
  acte('acte', 'Actes', 'Acte / prestation', 'Actes & prestations', ['acte', 'actes', 'prestation', 'prestations']),
  piece('piece', 'Certificats', 'Certificat / attestation', 'Certificats & attestations', ['certificat', 'certificats', 'attestation', 'attestations', 'piece', 'pieces']),
  resultat('resultat', 'Résultats', 'Résultat de laboratoire', 'Résultats de laboratoire', ['resultat', 'resultats', 'labo', 'laboratoire']),
  prescripteur('prescripteur', 'Prescripteurs', 'Prescripteur / exécutant', 'Prescripteurs & exécutants', ['prescripteur', 'prescripteurs', 'executant', 'executants', 'soignant', 'soignants']),
  analyse('analyse', 'Analyses', 'Analyse (catalogue)', 'Analyses du catalogue', ['analyse', 'analyses', 'examen', 'examens']),
  compte('compte', 'Comptes', 'Compte comptable', 'Plan comptable', ['compte', 'comptes', 'plan']);

  const TypeFiche(this.code, this.prefixe, this.libelle, this.pluriel, this.mots);

  /// Identifiant technique stable (clé de la cible, jamais renommé).
  final String code;

  /// Le mot qui, suivi de « : », limite la recherche à ce type (« Patients : dupont ») : celui que proposent les puces du modal.
  final String prefixe;

  /// La pastille d'un résultat (singulier) et le titre de son groupe (pluriel).
  final String libelle, pluriel;

  /// Les mots (sans accent, minuscules) qui, suivis de « : », limitent la recherche à ce type (« Patients : dupont »).
  final List<String> mots;
}

/// Une chose qu'on peut retrouver : son type, son identifiant (la fiche s'ouvre PAR IDENTIFIANT, jamais par une liste filtrée), ce qu'on affiche, ce qu'on cherche, et l'écran de sa fiche.
class EntreeRecherche {
  const EntreeRecherche({
    required this.type,
    required this.id,
    required this.libelle,
    required this.sousTitre,
    required this.champs,
    required this.ecran,
    this.icone = 'circle',
  });
  final TypeFiche type;
  final String id, libelle, sousTitre, ecran, icone;

  /// Les textes où l'on cherche (nom, code, numéro, référence, sigle…). Jamais une donnée masquée au rôle.
  final List<String> champs;
}

/// Un résultat classé : `rang` 0 (identique) à 3 (contient) ; plus petit = meilleur.
class ResultatEntree {
  const ResultatEntree(this.entree, this.rang);
  final EntreeRecherche entree;
  final int rang;
}

class GroupeEntrees {
  const GroupeEntrees(this.type, this.resultats);
  final TypeFiche type;
  final List<ResultatEntree> resultats;
}

/// La requête après analyse : le type demandé (« Patients : … »), le terme cherché.
class RequeteFiches {
  const RequeteFiches(this.filtre, this.terme);
  final TypeFiche? filtre;
  final String terme;
}

/// LA RECHERCHE DES FICHES, en Dart pur (partagée par le poste, le mobile et la mère) : analyse du filtre de type, rang, groupes. Le DROIT de voir la fiche cible est un prédicat
/// reçu (`autorise(écran)`) : une entrée dont l'écran de fiche n'est pas ouvert au rôle n'est jamais proposée (RG-13).
class RechercheFiches {
  const RechercheFiches._();

  /// « Patients : dupont » → (patient, « dupont ») ; un mot de type inconnu avant « : » n'est pas un filtre (« Dr : dupont » cherche tel quel).
  static RequeteFiches analyser(String requete) {
    final i = requete.indexOf(':');
    if (i > 0) {
      final mot = normaliser(requete.substring(0, i)).trim();
      for (final t in TypeFiche.values) {
        if (t.mots.contains(mot)) return RequeteFiches(t, requete.substring(i + 1).trim());
      }
    }
    return RequeteFiches(null, requete.trim());
  }

  /// La correspondance tolérante de toute la recherche globale : sans casse ni accents, au pluriel près (chaque mot de la requête, privé de son « s » ou « x » final, doit figurer dans
  /// le texte), tous les mots voulus dans n'importe quel ordre. Une requête vide ne correspond à rien.
  static bool correspondTolerant(Object? botte, String requete) {
    final texte = normaliser(botte);
    final mots = [for (final m in normaliser(requete).split(RegExp(r'\s+'))) if (m.isNotEmpty) _racine(m)];
    return mots.isNotEmpty && mots.every(texte.contains);
  }

  /// Un mot de la requête, privé de son « s » ou « x » final (« fournisseurs » → « fournisseur »).
  static String _racine(String m) => m.length > 3 && (m.endsWith('s') || m.endsWith('x')) ? m.substring(0, m.length - 1) : m;

  /// Le rang d'un texte pour des mots de requête déjà normalisés : 0 identique, 1 commence par la requête, 2 un mot du texte commence par chaque mot, 3 contient chaque mot ; `null` sinon.
  static int? _rang(String texte, String brut, List<String> mots) {
    final t = normaliser(texte);
    if (t.isEmpty) return null;
    if (t == brut) return 0;
    if (t.startsWith(brut)) return 1;
    final dansTexte = t.split(RegExp(r'[^a-z0-9]+')).where((m) => m.isNotEmpty).toList();
    var debuts = true;
    for (final m in mots) {
      if (!t.contains(m)) return null;
      if (!dansTexte.any((x) => x.startsWith(m))) debuts = false;
    }
    return debuts ? 2 : 3;
  }

  /// Le rang d'une entrée : le meilleur de ses champs, le libellé comptant au même titre.
  static int? rangDe(EntreeRecherche e, String terme) {
    final brut = normaliser(terme).trim();
    final mots = [for (final m in brut.split(RegExp(r'\s+'))) if (m.isNotEmpty) _racine(m)];
    if (mots.isEmpty) return null;
    int? meilleur;
    for (final c in [e.libelle, ...e.champs]) {
      final r = _rang(c, brut, mots);
      if (r != null && (meilleur == null || r < meilleur)) meilleur = r;
    }
    // Plusieurs mots répartis sur plusieurs champs (« dupont CBG/12 ») : ils doivent tous figurer dans l'ensemble.
    if (meilleur == null) {
      final tout = normaliser([e.libelle, ...e.champs].join(' '));
      if (mots.every(tout.contains)) meilleur = 3;
    }
    return meilleur;
  }

  /// Les groupes de résultats : seules les entrées dont la fiche est ouverte au rôle ([autorise]) ; au plus [max] par type (le double quand un type est demandé) ; dans un groupe, le meilleur
  /// rang d'abord puis l'ordre alphabétique du libellé ; les groupes se classent par leur meilleur rang puis par l'ordre des types. Moins de deux caractères : rien.
  static List<GroupeEntrees> chercher(
    Iterable<EntreeRecherche> entrees,
    String requete, {
    required bool Function(String ecran) autorise,
    required int max,
  }) {
    final r = analyser(requete);
    if (r.terme.length < 2) return const [];
    final droits = <String, bool>{};
    final par = <TypeFiche, List<ResultatEntree>>{};
    for (final e in entrees) {
      if (r.filtre != null && e.type != r.filtre) continue;
      final rang = rangDe(e, r.terme);
      if (rang == null) continue;
      if (!(droits[e.ecran] ??= autorise(e.ecran))) continue;
      (par[e.type] ??= []).add(ResultatEntree(e, rang));
    }
    final limite = r.filtre != null ? max * 2 : max;
    final groupes = <GroupeEntrees>[];
    for (final t in TypeFiche.values) {
      final l = par[t];
      if (l == null) continue;
      l.sort((a, b) {
        final c = a.rang.compareTo(b.rang);
        return c != 0 ? c : normaliser(a.entree.libelle).compareTo(normaliser(b.entree.libelle));
      });
      groupes.add(GroupeEntrees(t, l.take(limite).toList()));
    }
    groupes.sort((a, b) {
      final c = a.resultats.first.rang.compareTo(b.resultats.first.rang);
      return c != 0 ? c : a.type.index.compareTo(b.type.index);
    });
    return groupes;
  }
}
