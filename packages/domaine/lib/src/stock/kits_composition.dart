/// LA COMPOSITION DES KITS D'URGENCE (Direction, 09/12/2026, point M ; registre VM-25) : une composition de RÉFÉRENCE par type de kit (urgences, maternité, bloc opératoire),
/// ADOPTÉE par la Direction le 09/12/2026, à contresigner par le pharmacien et le médecin chef (l'administrateur peut aussi valider). Chaque composition est un réglage texte
/// DATÉ du registre des paramètres, géré par le CRUD des listes (L2, `listes_crud.dart`) : ajouter un produit, changer sa quantité, archiver une ligne ; une nouvelle version
/// datée par enregistrement. Les produits sont nommés par leur DCI, sans marque.
///
/// Le CONTRÔLE d'un kit compare son contenu à la composition EN VIGUEUR : il est « non conforme » s'il manque un produit, si une quantité est insuffisante ou si un produit
/// est périmé. Une ligne se LIE au référentiel produits quand le produit y existe (même DCI ou même désignation) ; sinon elle garde son libellé. Fonctions PURES.
library;

import '../format/recherche.dart' show normaliser;
import '../parametres/listes_crud.dart' show lireListeReglable, listeActifs;
import '../parametres/parametres.dart' show DefinitionParametre, TypeParametre, adopteALInstallation;

typedef FicheKit = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
num? _nb(Object? v) => v is num ? v : num.tryParse(_t(v).replaceAll(',', '.'));
String _k(Object? v) => normaliser(_t(v)).trim().replaceAll(RegExp(r'\s+'), ' ');

const String cleKitCompositionUrgences = 'stock.kitsUrgence.compositionUrgences';
const String cleKitCompositionMaternite = 'stock.kitsUrgence.compositionMaternite';
const String cleKitCompositionBloc = 'stock.kitsUrgence.compositionBloc';

/// Les trois compositions de référence.
const List<String> kitClesComposition = [cleKitCompositionUrgences, cleKitCompositionMaternite, cleKitCompositionBloc];

// RD-N77 (09/12/2026) : la date d'adoption est une donnée de la version (`adopteLe`), jamais écrite dans la source.
// Décision de l'utilisateur du 10/12/2026 : la date d'adoption est celle de l'installation (version 0 semée) ; ici, la marque seule.
const String _adopteLe = adopteALInstallation;
const String _source = 'Adopté par la Direction, à contresigner par le pharmacien et le médecin chef (VM-25)';

/// La composition de référence d'un kit rangé au [lieu] (liste des lieux réglable) : urgences, maternité ou bloc opératoire ; `null` pour un autre lieu (sa composition se
/// saisit alors au kit, comme avant).
String? kitCleCompositionDuLieu(Object? lieu) {
  final l = _k(lieu);
  if (l.contains('urgence')) return cleKitCompositionUrgences;
  if (l.contains('matern')) return cleKitCompositionMaternite;
  if (l.contains('bloc')) return cleKitCompositionBloc;
  return null;
}

/// LES LIGNES de la composition [texte] (le réglage en vigueur) : les lignes ACTIVES, avec leur quantité, LIÉES au référentiel [produits] quand le produit y existe
/// (DCI ou désignation identique, sans casse ni accents) — `{code, produit, quantite, produitId?}`.
List<FicheKit> kitCompositionDe(Object? texte, {Iterable<FicheKit> produits = const []}) {
  String? lie(String libelle) {
    final k = _k(libelle);
    for (final p in produits) {
      if (p['statut'] == 'archive') continue;
      if (_k(p['dci']) == k || _k(p['designation']) == k || _k(p['nom']) == k) return _t(p['id']);
    }
    return null;
  }

  return [
    for (final e in listeActifs(lireListeReglable(texte)))
      {
        'code': e.code,
        'produit': e.libelle,
        'quantite': e.quantite ?? 1,
        if (lie(e.libelle) case final id?) 'produitId': id,
      }
  ];
}

/// La clé d'une ligne de composition ou de contenu : son produit lié, sinon son code.
String kitCleLigne(FicheKit l) => _t(l['produitId']).isNotEmpty ? _t(l['produitId']) : _t(l['code']);

const String kitEcartManquant = 'manquant';
const String kitEcartInsuffisant = 'insuffisant';
const String kitEcartPerime = 'perime';

const Map<String, String> kitLibellesEcart = {kitEcartManquant: 'Manquant', kitEcartInsuffisant: 'Quantité insuffisante', kitEcartPerime: 'Périmé'};

/// LES ÉCARTS du [contenu] d'un kit à sa [composition], au [jour] (AAAA-MM-JJ). [contenu] : `{code ou produitId, quantite, peremption?}`. Pour chaque ligne de la composition :
/// absente ou à 0 → « manquant » ; sous la quantité attendue → « insuffisant » ; péremption ANTÉRIEURE au jour → « périmé ». Chaque écart porte la quantité à réassortir
/// (`quantite`), l'attendu et le présent. Vide : le kit est conforme.
List<FicheKit> kitEcartsContenu(List<FicheKit> composition, Iterable<FicheKit> contenu, {required String jour}) {
  final parCle = {for (final c in contenu) kitCleLigne(c): c};
  final out = <FicheKit>[];
  for (final l in composition) {
    final attendu = (_nb(l['quantite']) ?? 1).toInt();
    final c = parCle[kitCleLigne(l)] ?? parCle[_t(l['code'])];
    final present = (_nb(c?['quantite']) ?? 0).toInt();
    final peremption = _t(c?['peremption']);
    final String? motif;
    final int aReassortir;
    if (c == null || present <= 0) {
      motif = kitEcartManquant;
      aReassortir = attendu;
    } else if (peremption.length >= 10 && peremption.substring(0, 10).compareTo(jour) < 0) {
      motif = kitEcartPerime;
      aReassortir = attendu;
    } else if (present < attendu) {
      motif = kitEcartInsuffisant;
      aReassortir = attendu - present;
    } else {
      motif = null;
      aReassortir = 0;
    }
    if (motif != null) {
      out.add({
        'code': l['code'],
        if (_t(l['produitId']).isNotEmpty) 'produitId': l['produitId'],
        'produit': l['produit'],
        'motif': motif,
        'attendu': attendu,
        'present': present,
        'quantite': aReassortir,
      });
    }
  }
  return out;
}

/// LE CONTRÔLE d'un kit par son CONTENU : la fiche du contrôle (date, agent, écarts sous `manquants` — la forme que lisent l'état du kit et son réassort —, la composition
/// comparée). Conforme quand aucun écart.
FicheKit kitControleParContenu(List<FicheKit> composition, Iterable<FicheKit> contenu, {required String date, required String par, String observation = ''}) => {
      'date': date,
      'par': par,
      'manquants': kitEcartsContenu(composition, contenu, jour: date.length >= 10 ? date.substring(0, 10) : date),
      'composition': composition,
      if (observation.trim().isNotEmpty) 'observation': observation.trim(),
    };

/// LES GRAINES (M, 09/12/2026) : « code=Libellé ×quantité », produits nommés par leur DCI, une ligne par taille quand la décision dit « ×n chacune ».
const String _graineUrgences = 'adrenaline_1mg=Adrénaline 1 mg/ml ampoule ×10; '
    'atropine_1mg=Atropine 1 mg ampoule ×5; '
    'amiodarone_150mg=Amiodarone 150 mg ampoule ×6; '
    'glucose_30=Glucosé 30 % ampoule ×5; '
    'hydrocortisone_100mg=Hydrocortisone 100 mg ×4; '
    'diazepam_10mg=Diazépam 10 mg ampoule ×5; '
    'furosemide_20mg=Furosémide 20 mg ampoule ×5; '
    'salbutamol_nebulisation=Salbutamol solution pour nébulisation ×5; '
    'nacl_09_500=Sérum salé 0,9 % 500 ml ×4; '
    'ringer_lactate_500=Ringer lactate 500 ml ×4; '
    'ballon_adulte=Ballon insufflateur adulte avec masques ×1; '
    'ballon_enfant=Ballon insufflateur enfant avec masques ×1; '
    'guedel_0=Canule de Guedel taille 0 ×1; guedel_1=Canule de Guedel taille 1 ×1; guedel_2=Canule de Guedel taille 2 ×1; guedel_3=Canule de Guedel taille 3 ×1; guedel_4=Canule de Guedel taille 4 ×1; '
    'laryngoscope=Laryngoscope avec lames ×1; '
    'sondes_intubation=Sondes d’intubation 3 à 8 (jeu) ×1; '
    'catheter_14g=Cathéter IV 14G ×2; catheter_16g=Cathéter IV 16G ×2; catheter_18g=Cathéter IV 18G ×2; catheter_20g=Cathéter IV 20G ×2; catheter_22g=Cathéter IV 22G ×2; catheter_24g=Cathéter IV 24G ×2; '
    'perfuseur=Perfuseur ×5; '
    'seringue_2ml=Seringue 2 ml ×5; seringue_5ml=Seringue 5 ml ×5; seringue_10ml=Seringue 10 ml ×5; seringue_20ml=Seringue 20 ml ×5; '
    'sonde_aspiration=Sonde d’aspiration ×3; '
    'lunettes_oxygene=Lunettes à oxygène ×3; '
    'masque_oxygene=Masque à oxygène ×3; '
    'lot_garrot=Garrot, compresses, gants, sparadrap (lot) ×1';

const String _graineMaternite = 'ocytocine_10ui=Ocytocine 10 UI ampoule ×10; '
    'misoprostol_200=Misoprostol 200 µg comprimé ×5; '
    'acide_tranexamique_1g=Acide tranexamique 1 g ampoule ×2; '
    'sulfate_magnesium_50=Sulfate de magnésium 50 % ampoule 10 ml ×4; '
    'gluconate_calcium_10=Gluconate de calcium 10 % ×2; '
    'nifedipine_ou_hydralazine=Nifédipine 10 mg ou hydralazine injectable (boîte) ×1; '
    'ringer_lactate_500=Ringer lactate 500 ml ×4; '
    'catheter_16g=Cathéter 16G ×4; '
    'catheter_18g=Cathéter 18G ×4; '
    'perfuseur=Perfuseur ×4; '
    'sonde_urinaire=Sonde urinaire avec poche ×2; '
    'ballon_neonatal=Ballon néonatal avec masques 0 et 1 ×1; '
    'aspirateur_mucosites=Aspirateur de mucosités ×2; '
    'clamp_cordon=Clamp de cordon ×4; '
    'champ_chaud=Champ chaud ×2; '
    'bonnet=Bonnet ×2';

const String _graineBloc = 'ephedrine_30mg=Éphédrine 30 mg ampoule ×5; '
    'adrenaline_1mg=Adrénaline 1 mg ampoule ×5; '
    'atropine_1mg=Atropine 1 mg ampoule ×5; '
    'naloxone_04mg=Naloxone 0,4 mg ampoule ×3; '
    'hydrocortisone_100mg=Hydrocortisone 100 mg ×2; '
    'salbutamol_aerosol=Salbutamol aérosol doseur ×1; '
    'nacl_09_500=Sérum salé 0,9 % 500 ml ×4; '
    'dantrolene_20mg=Dantrolène 20 mg flacon (dose initiale 2,5 mg/kg, quantité à valider par le pharmacien) ×12; '
    'masque_larynge_3=Masque laryngé taille 3 ×1; masque_larynge_4=Masque laryngé taille 4 ×1; masque_larynge_5=Masque laryngé taille 5 ×1; '
    'mandrin_intubation=Mandrin d’intubation difficile ×1; '
    'ballon_insufflateur=Ballon insufflateur avec masques ×1; '
    'sonde_aspiration=Sonde d’aspiration ×3';

/// Les trois définitions (versées au registre des paramètres).
List<DefinitionParametre> kitsCompositionDefinitionsParametres() => const [
      DefinitionParametre(
        cle: cleKitCompositionUrgences,
        famille: 'listes_m6',
        type: TypeParametre.texte,
        defaut: _graineUrgences,
        libelle: 'Kits d’urgence : composition du kit des urgences',
        aide: 'Les produits (DCI, sans marque) et le matériel du kit des urgences, chacun avec sa quantité. Se gère par « Gérer la liste » : ajouter un produit, changer sa quantité, archiver une ligne ; une nouvelle version datée. Adopté par la Direction, à contresigner par le pharmacien et le médecin chef.',
        source: _source,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Kits d’urgence (Pharmacie & Stocks)',
      ),
      DefinitionParametre(
        cle: cleKitCompositionMaternite,
        famille: 'listes_m6',
        type: TypeParametre.texte,
        defaut: _graineMaternite,
        libelle: 'Kits d’urgence : composition du kit de la maternité',
        aide: 'Les produits (DCI, sans marque) et le matériel du kit de la maternité, chacun avec sa quantité. Se gère par « Gérer la liste ». Adopté par la Direction, à contresigner par le pharmacien et le médecin chef.',
        source: _source,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Kits d’urgence (Pharmacie & Stocks)',
      ),
      DefinitionParametre(
        cle: cleKitCompositionBloc,
        famille: 'listes_m6',
        type: TypeParametre.texte,
        defaut: _graineBloc,
        libelle: 'Kits d’urgence : composition du kit du bloc opératoire',
        aide: 'Les produits (DCI, sans marque) et le matériel du kit du bloc opératoire, chacun avec sa quantité ; le dantrolène (12 flacons, dose initiale 2,5 mg/kg) : quantité à valider par le pharmacien. Se gère par « Gérer la liste ». Adopté par la Direction, à contresigner par le pharmacien et le médecin chef.',
        source: _source,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Kits d’urgence (Pharmacie & Stocks)',
      ),
    ];
