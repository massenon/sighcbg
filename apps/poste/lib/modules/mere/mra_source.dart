import '../../mere/client_mere.dart';

/// SOURCE DES ÉCRANS DE LA CONSOLE MÈRE (mere-supervision, appareils, conflits, à traiter, journal des opérations, plages et baux, lots).
///
/// Les écrans ne parlent pas au réseau : ils lisent cette interface, que les tests remplacent par un faux sans réseau. Deux sortes de lecture :
///  - celles que le moteur de synchronisation (`packages/sync_dart`, routes `/admin/*`) ANNONCE réellement : état, appareils et curseurs,
///    conflits, contrôles de santé, accusés d'un renvoi, dépôt d'un lot ; depuis le 24/11/2026, journal des opérations, plages et baux, lots déposés ;
///  - celle que le moteur garde en base mais n'expose par AUCUNE route (refus consolidés) : elle rend `null`, et l'écran dit « non disponible » au lieu
///    d'inventer une valeur. `null` n'est pas une liste vide : une liste vide se lit « rien à signaler », `null` se lit « la mère ne le dit pas ».
///    Un champ nul d'une lecture exposée (le reste d'une plage, la date d'un lot ancien) se lit de même « non disponible ».
abstract class SourceMra {
  Future<EtatMere> etat();
  Future<Supervision> supervision();
  Future<List<Conflit>> tousLesConflits();
  Future<void> trancher(int id, String decision);
  Future<void> sauvegarderMaintenant();
  Future<String> codeAppareil(String etiquette);
  Future<({String code, String cle})> codeMobile(String etiquette, {required String profil, String? fonction, String? service});

  /// Les mêmes codes AVEC la durée de validité que la mère annonce. Par défaut (une source qui ne la connaît pas) : aucune durée, et l'écran dit que la mère n'annonce rien.
  /// [attribution] : l'utilisateur système auquel le code est ATTRIBUÉ (`utilisateur`, `utilisateur_libelle`), la durée choisie (`validite_min`) et l'auteur (`par`) ; 24/11/2026.
  Future<CodeEmis> codeAppareilEmis(String etiquette, {String? profil, Map<String, Object?> attribution = const {}}) async => CodeEmis(code: await codeAppareil(etiquette));
  Future<CodeMobileEmis> codeMobileEmis(String etiquette, {required String profil, String? fonction, String? service, Map<String, Object?> attribution = const {}}) async {
    final r = await codeMobile(etiquette, profil: profil, fonction: fonction, service: service);
    return CodeMobileEmis(code: r.code, cle: r.cle);
  }

  Future<void> revoquer(String uuid);

  /// LE CRUD DE L'APPAIRAGE (24/11/2026) : `POST /admin/code/modifier`, `/admin/code/annuler`, `/admin/appareil/modifier`, `/admin/appareil/revoquer`, `GET /admin/appairage/journal`.
  /// Un refus de la mère remonte en [ErreurMere] (code, motif, geste).
  Future<Map<String, Object?>> appairage(String methode, String chemin, [Map<String, Object?>? corps]);
  Future<void> debloquer(String uuid);
  Future<void> renvoyerATous();

  /// Dépose un lot de tournée pour un mobile : rend le nombre de fiches RETENUES par la mère (une fiche inconnue d'elle est écartée).
  Future<int> composerLot(
      {required String uuid,
      required List<({String collection, String id})> fiches,
      int? dureeMs});

  /// La liste consolidée des refus : le moteur ne l'expose pas (voir l'en-tête) ; `null` = non disponible.
  Future<List<RefusMra>?> refus();

  /// LES TROIS LECTURES D'EXPLOITATION (routes de la mère du 24/11/2026) : `GET /admin/operations` (une page filtrée du journal), `GET /admin/plages-baux`, `GET /admin/lots`.
  Future<PageOperationsMra?> operations({FiltreOperationsMra filtre = const FiltreOperationsMra()});
  Future<PlagesBauxMra?> plagesEtBaux();
  Future<List<LotMra>?> lots();
}

/// Les filtres du journal des opérations, appliqués PAR LA MÈRE (le poste ne reçoit que la page demandée). `du` et `au` : horloge de l'appareil qui a fait le geste.
class FiltreOperationsMra {
  const FiltreOperationsMra({this.appareil, this.collection, this.famille, this.du, this.au, this.avant, this.limite});
  final String? appareil;
  final String? collection;
  final String? famille;
  final DateTime? du;
  final DateTime? au;

  /// Pagination : la page commence sous cette séquence (`suivant` de la page précédente).
  final int? avant;
  final int? limite;

  String requete() {
    final q = <String, String>{
      if (appareil != null && appareil!.isNotEmpty) 'appareil': appareil!,
      if (collection != null && collection!.isNotEmpty) 'collection': collection!,
      if (famille != null && famille!.isNotEmpty) 'famille': famille!,
      if (du != null) 'du': '${du!.millisecondsSinceEpoch}',
      if (au != null) 'au': '${au!.millisecondsSinceEpoch}',
      if (avant != null) 'avant': '$avant',
      if (limite != null) 'limite': '$limite',
    };
    return q.isEmpty ? '' : '?${Uri(queryParameters: q).query}';
  }
}

/// Une page du journal : les opérations, le total filtré, la séquence de la page suivante (nulle à la fin), les collections et familles présentes (choix des filtres).
class PageOperationsMra {
  const PageOperationsMra({required this.operations, required this.total, this.suivant, this.collections = const [], this.familles = const []});
  final List<OperationMra> operations;
  final int total;
  final int? suivant;
  final List<String> collections;
  final List<String> familles;

  static PageOperationsMra depuis(Map<String, Object?> r) => PageOperationsMra(
        operations: [
          for (final o in (r['operations'] as List? ?? const []).cast<Map>())
            OperationMra(
              seq: (o['seq'] as num).toInt(),
              appareil: '${o['appareil'] ?? ''}',
              type: '${o['type'] ?? ''}',
              collection: '${o['collection'] ?? ''}',
              famille: o['famille'] as String?,
              fiche: '${o['fiche'] ?? ''}',
              quand: o['quand'] is num ? DateTime.fromMillisecondsSinceEpoch((o['quand'] as num).toInt()) : null,
            )
        ],
        total: (r['total'] as num? ?? 0).toInt(),
        suivant: (r['suivant'] as num?)?.toInt(),
        collections: [for (final c in (r['collections'] as List? ?? const [])) '$c'],
        familles: [for (final c in (r['familles'] as List? ?? const [])) '$c'],
      );
}

/// Une opération REFUSÉE par la mère, telle que son accusé la nomme (code, motif, geste de correction).
class RefusMra {
  const RefusMra(
      {required this.appareil,
      required this.operation,
      required this.code,
      required this.motif,
      required this.geste,
      required this.quand});
  final String appareil;
  final String operation;
  final String code;
  final String motif;
  final String geste;
  final DateTime quand;
}

/// Une ligne du journal des opérations : la séquence est posée par la mère, jamais par l'horloge d'un poste (l'ordre est celui de la séquence).
/// `quand` est l'heure du geste SELON L'HORLOGE DE L'APPAREIL qui l'a fait ; nulle quand l'opération n'en porte pas. Le contenu (champs) n'est jamais lu.
class OperationMra {
  const OperationMra(
      {required this.seq,
      required this.appareil,
      required this.type,
      required this.collection,
      required this.fiche,
      this.famille,
      this.quand});
  final int seq;
  final DateTime? quand;
  final String appareil;
  final String type;
  final String collection;
  final String? famille;
  final String fiche;
}

/// Plage de numéros réservée à un appareil (`nom` : la série, `patients` pour les codes de dossier). `utilises` : les codes de la plage que la mère a DÉJÀ REÇUS
/// (un minimum : un poste hors ligne a pu en consommer d'autres) ; nul pour une série dont la mère ne garde que les bornes.
class PlageMra {
  const PlageMra(
      {required this.appareil,
      required this.debut,
      required this.fin,
      this.nom = 'patients',
      this.annee,
      this.utilises});
  final String appareil;
  final String nom;
  final int debut;
  final int fin;
  final int? annee;
  final int? utilises;

  int get taille => fin - debut + 1;

  /// Restants AU PLUS (taille moins les codes reçus) ; nul si la mère ne compte pas cette série.
  int? get restants => utilises == null ? null : (taille - utilises!).clamp(0, taille);
}

/// Bail de stock d'un appareil pour un article : la mère tient le RESTE ; `stock` (quantité de l'article à la mère), `reserve` (somme des restes de tous les baux de l'article)
/// et `disponible` (stock hors baux, RG-03) viennent de ses tables. `alloue` et `consomme` ne sont pas tenus : nuls, dits « non disponible ».
class BailMra {
  const BailMra(
      {required this.appareil,
      required this.article,
      required this.restant,
      this.stock,
      this.reserve,
      this.disponible,
      this.alloue,
      this.consomme});
  final String appareil;
  final String article;
  final num restant;
  final num? stock;
  final num? reserve;
  final num? disponible;
  final num? alloue;
  final num? consomme;
}

class PlagesBauxMra {
  const PlagesBauxMra(
      {required this.plages, required this.baux, this.provisoires});
  final List<PlageMra> plages;
  final List<BailMra> baux;

  /// Numéros PROV- à réconcilier : la mère les réconcilie à la réception (elle n'en garde aucun en attente) ; ceux d'un poste restent sur le poste. Nul : non disponible.
  final int? provisoires;

  static PlagesBauxMra depuis(Map<String, Object?> r) => PlagesBauxMra(
        plages: [
          for (final p in (r['plages'] as List? ?? const []).cast<Map>())
            PlageMra(
                appareil: '${p['appareil'] ?? ''}',
                nom: '${p['nom'] ?? 'patients'}',
                debut: (p['debut'] as num).toInt(),
                fin: (p['fin'] as num).toInt(),
                annee: (p['annee'] as num?)?.toInt(),
                utilises: (p['utilises'] as num?)?.toInt())
        ],
        baux: [
          for (final b in (r['baux'] as List? ?? const []).cast<Map>())
            BailMra(
                appareil: '${b['appareil'] ?? ''}',
                article: '${b['article'] ?? ''}',
                restant: (b['reste'] as num? ?? 0),
                stock: b['stock'] as num?,
                reserve: b['reserve'] as num?,
                disponible: b['disponible'] as num?)
        ],
      );
}

/// Un lot de tournée confié à un mobile. `depose` est nul pour un lot déposé avant le 24/11/2026 (la mère ne le datait pas) ; `remis` dit si la mère l'a remis au relais ;
/// `saisiesRemontees` est le RETOUR : les opérations que ce téléphone a fait remonter depuis le dépôt. `tournee` et `saisiesNonParties` ne sont pas tenus par la mère : nuls.
class LotMra {
  const LotMra(
      {required this.appareil,
      required this.dossiers,
      required this.depose,
      required this.expire,
      this.n,
      this.catalogue = 0,
      this.remis,
      this.saisiesRemontees,
      this.tournee,
      this.saisiesNonParties});
  final String appareil;
  final int? n;
  final String? tournee;
  final int dossiers;
  final int catalogue;
  final DateTime? depose;
  final DateTime expire;
  final bool? remis;
  final int? saisiesRemontees;
  final int? saisiesNonParties;

  static List<LotMra> depuis(Map<String, Object?> r) => [
        for (final l in (r['lots'] as List? ?? const []).cast<Map>())
          LotMra(
              appareil: '${l['appareil'] ?? ''}',
              n: (l['n'] as num?)?.toInt(),
              dossiers: (l['dossiers'] as num? ?? 0).toInt(),
              catalogue: (l['catalogue'] as num? ?? 0).toInt(),
              depose: l['le'] is num ? DateTime.fromMillisecondsSinceEpoch((l['le'] as num).toInt()) : null,
              expire: DateTime.fromMillisecondsSinceEpoch((l['expire'] as num? ?? 0).toInt()),
              remis: l['remis'] as bool?,
              saisiesRemontees: (l['saisies_remontees'] as num?)?.toInt())
      ];
}

/// Adaptateur sur le service HTTP de la mère (`ClientMere`) : appelle ce que la mère accepte, rend `null` pour ce qu'elle n'expose pas.
class SourceMraClient implements SourceMra {
  SourceMraClient(this.client);
  final ClientMere client;

  @override
  Future<EtatMere> etat() => client.etat();
  @override
  Future<Supervision> supervision() => client.supervision();
  @override
  Future<List<Conflit>> tousLesConflits() => client.tousLesConflits();
  @override
  Future<void> trancher(int id, String decision) =>
      client.trancher(id, decision);
  @override
  Future<void> sauvegarderMaintenant() => client.sauvegarderMaintenant();
  @override
  Future<String> codeAppareil(String etiquette) =>
      client.codeAppareil(etiquette);
  @override
  Future<({String code, String cle})> codeMobile(String etiquette, {required String profil, String? fonction, String? service}) =>
      client.codeMobile(etiquette, profil: profil, fonction: fonction, service: service);
  @override
  Future<CodeEmis> codeAppareilEmis(String etiquette, {String? profil, Map<String, Object?> attribution = const {}}) =>
      client.emettreCodeAppareil(etiquette, profil: profil, attribution: attribution);

  @override
  Future<Map<String, Object?>> appairage(String methode, String chemin, [Map<String, Object?>? corps]) => client.brut(methode, chemin, corps);
  @override
  Future<CodeMobileEmis> codeMobileEmis(String etiquette, {required String profil, String? fonction, String? service, Map<String, Object?> attribution = const {}}) =>
      client.codeMobileEmis(etiquette, profil: profil, fonction: fonction, service: service, attribution: attribution);
  @override
  Future<void> revoquer(String uuid) => client.revoquer(uuid);
  @override
  Future<void> debloquer(String uuid) => client.debloquer(uuid);
  @override
  Future<void> renvoyerATous() => client.renvoyerATous();
  @override
  Future<int> composerLot(
          {required String uuid,
          required List<({String collection, String id})> fiches,
          int? dureeMs}) =>
      client.composerLot(uuid: uuid, fiches: fiches, dureeMs: dureeMs);

  // Le moteur garde les refus en base (table `resultats`) mais n'a aucune route pour les lire.
  @override
  Future<List<RefusMra>?> refus() async => null;
  // Les routes d'exploitation (24/11/2026) : un refus de la mère remonte en `ErreurMere` (code, motif, geste) et l'écran le dit dans sa bannière.
  @override
  Future<PageOperationsMra?> operations({FiltreOperationsMra filtre = const FiltreOperationsMra()}) async =>
      PageOperationsMra.depuis(await client.brut('GET', '/admin/operations${filtre.requete()}'));
  @override
  Future<PlagesBauxMra?> plagesEtBaux() async => PlagesBauxMra.depuis(await client.brut('GET', '/admin/plages-baux'));
  @override
  Future<List<LotMra>?> lots() async => LotMra.depuis(await client.brut('GET', '/admin/lots'));
}

/// Source par défaut quand l'écran est monté sans client (tests, aperçus) : la coque d'un poste mère la fournit via `ecransMEREPour`.
class FournisseurMra {
  FournisseurMra._();
  static SourceMra? parDefaut;
}
