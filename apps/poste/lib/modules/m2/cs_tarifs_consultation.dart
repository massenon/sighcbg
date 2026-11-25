import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../cfg/cft_tarifs.dart' show ouvrirPrixPrestation;
import '../cfg/tarifs_ecran.dart' show tarifsDeLEcran;
import 'sp_commun.dart';

/// LES TARIFS DE CONSULTATION (demande de la Direction, 21/11/2026) : un écran pour fixer le prix de chaque type de consultation (généraliste, domicile, chaque spécialité exercée, visite
/// médicale…), afin que le formulaire « Nouvelle consultation » CHOISISSE un tarif au lieu de le saisir. Aucune liste n'est écrite ici : les types viennent des prestations de la famille
/// `CONSULTATION` du référentiel de prix et des fiches de la collection `specialites` ; les prix viennent du MOTEUR des prix (`TarifsPoste`, version en vigueur à la date de la pièce).
/// Ce fichier ne garde aucun prix et n'en invente aucun : un type sans prix en vigueur se dit « à valider », jamais zéro.

/// Le code de la famille de prix des consultations (l'énumération structurelle `enumFamillesTarif` ; le libellé affiché vient du réglage).
const familleTarifConsultation = 'CONSULTATION';

/// Le préfixe de la valeur d'un type qui est une spécialité (la valeur d'un type de prestation est son code de prix).
const _prefixeSpecialite = 'spec:';

/// Un type de consultation offert : une prestation de prix de la famille consultation, ou une spécialité exercée.
class TypeConsultation {
  const TypeConsultation({required this.valeur, required this.libelle, this.codePrix, this.specialite, this.specialiteLibelle});

  /// La valeur du champ « Type de consultation » : le code de la prestation, ou `spec:<code de la spécialité>`.
  final String valeur;
  final String libelle;

  /// Le code de la prestation de prix qui tarife ce type ; `null` : aucune prestation ne lui est rattachée (prix « à valider »).
  final String? codePrix;

  /// La spécialité (code et libellé) quand le type en est une.
  final String? specialite;
  final String? specialiteLibelle;
  bool get estSpecialite => specialite != null;
}

/// Le prix en vigueur d'un type à un jour : ce que le moteur des prix donne, jamais une valeur par défaut.
class PrixConsultation {
  const PrixConsultation({this.na, this.pa, this.etatAssure = 'manquant', this.provisoire = false, this.depuis, this.version});
  final num? na;
  final num? pa;
  final String etatAssure;
  final bool provisoire;
  final String? depuis;
  final int? version;

  /// Aucun prix en vigueur : « à valider ».
  bool get absent => na == null;
}

/// Les types de consultation offerts, TIRÉS DES DONNÉES : toutes les prestations actives de la famille consultation, puis une entrée par spécialité active (rattachée à sa prestation par
/// `acteConsultation` quand la fiche le dit). Un type n'existe que s'il est dans les données : ajouter une prestation ou une spécialité l'ajoute ici, sans une ligne de code.
List<TypeConsultation> typesConsultation(Magasin m) {
  final h = TarifsPoste.lire(m);
  final specs = specialitesActives(m);
  // Une prestation ouverte POUR une spécialité (champ `codePrixConsultation` de la spécialité) paraît par l'entrée de sa spécialité, jamais deux fois.
  // (y compris celle d'une spécialité ARCHIVÉE : elle quitte les choix avec elle.)
  final deSpecialite = {for (final s in colSpecialites(m).toutes) if ('${s['codePrixConsultation'] ?? ''}'.isNotEmpty) '${s['codePrixConsultation']}'};
  final out = <TypeConsultation>[
    for (final p in h.tarifs)
      if (p['statut'] != 'archive' && p['famille'] == familleTarifConsultation && !deSpecialite.contains('${p['code']}'))
        TypeConsultation(valeur: '${p['code']}', libelle: '${p['libelle']}', codePrix: '${p['code']}'),
  ];
  for (final s in specs) {
    out.add(TypeConsultation(
        valeur: '$_prefixeSpecialite${s['code']}',
        libelle: 'Consultation — ${libelleSpec(s)}',
        codePrix: codePrixDeSpecialite(h, s),
        specialite: '${s['code']}',
        specialiteLibelle: libelleSpec(s)));
  }
  return out;
}

/// Le code de la prestation de prix qui tarife la consultation de la spécialité [s] : l'acte de consultation du répertoire (`acteConsultation`), sinon la prestation ouverte pour elle
/// (`codePrixConsultation`) ; `null` quand aucune n'est rattachée ou qu'elle est archivée.
String? codePrixDeSpecialite(ReferentielTarifs h, Map<String, Object?> s) {
  for (final cle in const ['acteConsultation', 'codePrixConsultation']) {
    final ref = '${s[cle] ?? ''}';
    if (ref.isEmpty) continue;
    final p = h.parActe[ref] ?? h.parCode[ref];
    if (p != null && p['statut'] != 'archive') return '${p['code']}';
  }
  return null;
}

/// « VICE VERSA » ET « AUTOMATIQUE » (Direction, 24/11/2026) : chaque spécialité active sans prestation de consultation reçoit la sienne, ouverte au référentiel des prix (famille consultation)
/// SANS AUCUNE VERSION : « sans prix en vigueur, à valider ». L'écran « Tarifs de consultation » la montre « à valider » et il suffit de la tarifer ; aucun prix n'est écrit ici, jamais zéro.
/// Le code de la prestation se déduit du code de la spécialité (`CONS-<CODE>`) ; la spécialité garde le lien (`codePrixConsultation`). Une spécialité déjà rattachée (acte de consultation
/// du répertoire ou prestation déjà ouverte) n'est pas touchée : l'opération est rejouable. La DAF est prévenue (une notification par prestation). La MÈRE seule écrit les prix (famille R) :
/// un fileul qui crée une spécialité la voit ouverte quand la mère l'a reçue. Rend les codes ouverts.
List<String> assurerConsultationsSpecialites(Magasin m, {DateTime Function()? horloge}) {
  final h = TarifsPoste.lire(m);
  // Référentiel absent (poste neuf, avant la reprise des prix) : rien n'est inventé.
  if (h.vide) return const [];
  final ouverts = <String>[];
  for (final s in specialitesActives(m)) {
    final code = '${s['code'] ?? ''}'.trim();
    if (code.isEmpty || codePrixDeSpecialite(h, s) != null) continue;
    final prix = codePrestationDeSpecialite(code);
    final libelle = 'Consultation — ${libelleSpec(s)}';
    try {
      if (h.parCode[prix] == null) {
        m.collection(tarCollectionTarifs).inserer({
          'id': prix,
          'code': prix,
          'libelle': libelle,
          'famille': familleTarifConsultation,
          'secteur': libelleSpec(s),
          'codeSpecialite': code,
          'statut': 'actif',
          'source': 'Ouverte à la création de la spécialité « ${libelleSpec(s)} », sans prix (24/11/2026)',
        });
        m.journaliser('Spécialité créée sans tarif de consultation : prestation ouverte', 'CFG', 'prix', prix, null, {'libelle': libelle, 'état': 'sans prix en vigueur, à valider'});
        final dejaPrevenue = m.collection('notifications').toutes.any((n) => n['type'] == 'prix_a_tarifer' && n['reference'] == prix && n['statut'] != 'archive');
        if (!dejaPrevenue) {
          m.collection('notifications').inserer({
            'type': 'prix_a_tarifer',
            'poste': posteEditeursEcran(ecranTarifsEtPrix),
            'ecran': ecranTarifsEtPrix,
            'destinataire': null,
            'libelle': 'Consultation sans prix à tarifer : ${libelleSpec(s)}',
            'detail': 'La spécialité « ${libelleSpec(s)} » vient d’être créée. Sa consultation n’est pas facturable tant que son prix n’est pas arrêté : « Tarifs de consultation » (« à valider »), puis le Oui de la décision.',
            'priorite': 'normale',
            'reference': prix,
            'lue': false,
            'creeLe': (horloge ?? DateTime.now)().toUtc().toIso8601String(),
            'statut': 'actif',
          }, prefixe: 'NOT');
        }
      }
      colSpecialites(m).mettreAJour(s['id'], {'codePrixConsultation': prix});
      ouverts.add(prix);
    } on EcritureRefusee {
      // Configuration tenue par la mère : la prestation s'ouvre là-bas.
    }
  }
  return ouverts;
}

/// Le code de la prestation de consultation ouverte pour la spécialité [code] : UNE règle, lue par l'ouverture automatique et par « Fixer le prix » de « Tarifs de consultation ».
String codePrestationDeSpecialite(String code) {
  final prix = 'CONS-${code.toUpperCase()}';
  return prix;
}

/// Le type de valeur [valeur], s'il est offert.
TypeConsultation? typeConsultationDe(Magasin m, Object? valeur) => typesConsultation(m).where((t) => t.valeur == '$valeur').firstOrNull;

/// Le prix du type [t] en vigueur au [jour] (`AAAA-MM-JJ`), lu du moteur des prix.
PrixConsultation prixDuType(Magasin m, TypeConsultation t, String jour) {
  final h = TarifsPoste.lire(m);
  final p = t.codePrix == null ? null : h.parCode[t.codePrix];
  final s = p == null ? null : h.instantane(p, jour);
  if (s == null || s.na == null) return const PrixConsultation();
  return PrixConsultation(na: s.na, pa: s.pa, etatAssure: s.etatAssure, provisoire: s.provisoire, depuis: s.dateEffet, version: s.version);
}

/// Les colonnes du prix d'un type : ce que le champ « Tarif » du formulaire PROPOSE (une sélection, jamais une saisie). `na` : non assuré ; `pa` : assuré, quand la version en porte un montant.
List<OptionChamp> optionsTarifDuPrix(PrixConsultation p) => [
      if (p.na != null) OptionChamp('na', '${p.etatAssure == 'unique' ? 'Prix unique' : 'Non assuré'} — ${money(p.na)}'),
      if (p.na != null && p.etatAssure == 'montant' && p.pa != null) OptionChamp('pa', 'Assuré — ${money(p.pa)}'),
    ];

/// Le montant de la colonne [colonne] (`na` ou `pa`) ; `null` quand la colonne n'existe pas pour ce prix.
num? montantDeLaColonne(PrixConsultation p, Object? colonne) => colonne == 'pa' ? (p.etatAssure == 'montant' ? p.pa : null) : p.na;

/// Le REFUS NOMMÉ (code, motif, geste) d'une consultation d'un type sans prix en vigueur : il renvoie vers l'écran « Tarifs de consultation ».
RefusTarif refusSansPrixConsultation(TypeConsultation t) => RefusTarif(
    'TARIF_CONSULTATION_ABSENT',
    'Aucun prix n’est en vigueur pour « ${t.libelle} » : le tarif se choisit, il ne se saisit pas (et un prix absent n’est jamais zéro).',
    'Ouvrir l’écran « Tarifs de consultation » (RDV, Visites & Consultations), proposer le prix de ce type, le faire valider, puis recommencer.');

/// `m2-tarifs-consultation` — « Tarifs de consultation » : le prix en vigueur de chaque type de consultation, et la commande « Proposer / Modifier le prix » qui ouvre la même modale que « Tarifs et prix ».
class EcranTarifsConsultation extends StatelessWidget with EcranMaquette {
  const EcranTarifsConsultation({super.key});

  @override
  String get titre => 'Tarifs de consultation';

  @override
  String get description => 'Le prix en vigueur de chaque type de consultation (généraliste, domicile, spécialités), choisi par « Nouvelle consultation » au lieu d’être saisi.';

  @override
  String get regle =>
      'Les types de consultation viennent du référentiel de prix (famille consultation) et des spécialités exercées ; les prix sont ceux du moteur des prix, à la date de la consultation. '
      'Le formulaire « Nouvelle consultation » propose ce prix en sélection : sans prix en vigueur, la consultation est refusée et renvoie ici. Un prix absent se dit « à valider », jamais zéro. '
      'Proposer un prix et le valider restent deux droits : la modale est celle de « Tarifs et prix ».';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([m.collection('tarifs'), m.collection('versionsTarif'), colSpecialites(m)]),
        builder: (ctx, _) => _Corps(c: c, ecran: ctx));
  }
}

class _Corps extends StatelessWidget {
  const _Corps({required this.c, required this.ecran});
  final ContexteEcran c;
  final BuildContext ecran;

  /// Le poste de prix de CET écran : proposer un prix est le geste réservé « décider un prix » (jamais le droit d'éditer l'écran, que la matrice ne donne pas ici).
  TarifsPoste get _poste => tarifsDeLEcran(c, peutEditerEcran: tarifsDeLEcran(c).peutDecider);

  void _proposer(TypeConsultation t) {
    final poste = _poste;
    if (t.codePrix != null) {
      ouvrirPrixPrestation(ecran, c, code: t.codePrix, tarifs: poste);
    } else {
      // Aucune prestation de prix n'est rattachée à la spécialité : la modale de PRIX (« Fixer le prix », jamais « Nouvelle prestation », Direction 25/11/2026) s'ouvre préremplie (code déduit
      // comme à l'ouverture automatique, `CONS-<CODE>`, famille, libellé, spécialité) ; la prestation naît avec son prix et la spécialité s'y rattache.
      ouvrirPrixPrestation(ecran, c, tarifs: poste, creation: {
        if ((t.specialite ?? '').isNotEmpty) 'code': codePrestationDeSpecialite(t.specialite!),
        'libelle': t.libelle,
        'famille': familleTarifConsultation,
        'secteur': t.specialiteLibelle,
        'specialite': t.specialite,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = c.magasin;
    final jour = tarIso(c.aujourdhui);
    final peutProposer = _poste.peutDecider;
    final types = typesConsultation(m);
    final lignes = <Map<String, Object?>>[
      for (final t in types)
        () {
          final p = prixDuType(m, t, jour);
          final partage = t.codePrix == null ? 0 : types.where((x) => x.codePrix == t.codePrix).length;
          return <String, Object?>{
            'id': t.valeur,
            'type': t,
            'libelle': t.libelle,
            'origine': t.estSpecialite ? 'Spécialité' : 'Prestation de consultation',
            'code': t.codePrix ?? '',
            'na': p.na,
            'pa': p.pa,
            'etatAssure': p.etatAssure,
            'provisoire': p.provisoire,
            'depuis': p.depuis,
            'partage': partage,
            'etat': p.absent ? 'À valider' : (p.provisoire ? 'Provisoire' : 'En vigueur'),
          };
        }()
    ];
    final sansPrix = lignes.where((l) => l['na'] == null).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!peutProposer)
        const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: NoteSigh('Lecture seule : proposer ou modifier un prix est un geste réservé (« décider un prix »). Les prix se lisent ici ; la décision se demande à un profil qui détient ce geste.',
                ton: TonSigh.attention)),
      if (sansPrix > 0)
        Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: NoteSigh(
                '$sansPrix type${sansPrix > 1 ? 's' : ''} de consultation ${sansPrix > 1 ? 'n’ont' : 'n’a'} pas de prix en vigueur (« à valider ») : une consultation de ce type est refusée tant que son prix n’est pas décidé.',
                key: const Key('tarifs-consultation:sans-prix'),
                ton: TonSigh.attention,
                icone: LucideIcons.circleAlert)),
      TableauSigh(
        titre: 'Types de consultation et prix en vigueur',
        lignes: lignes,
        taillePage: 50,
        nomExport: 'tarifs-consultation',
        libelleRecherche: 'Rechercher un type de consultation…',
        messageVide: 'Aucun type de consultation : le référentiel de prix ne porte aucune prestation de la famille consultation et aucune spécialité n’est exercée.',
        alClicLigne: peutProposer ? (r) => _proposer(r['type'] as TypeConsultation) : null,
        colonnes: [
          const ColonneTableau(cle: 'libelle', libelle: 'Type de consultation'),
          const ColonneTableau(cle: 'origine', libelle: 'Origine'),
          ColonneTableau(
              cle: 'code',
              libelle: 'Code de prix',
              texte: (r) => '${r['code'] == '' ? 'non rattaché' : r['code']}${(r['partage'] as int) > 1 ? ' · prix partagé' : ''}'),
          ColonneTableau(
              cle: 'na',
              libelle: 'Prix non assuré',
              droite: true,
              valeur: (r) => r['na'] ?? -1,
              texte: (r) => r['na'] == null ? 'à valider' : money(r['na'], avecDevise: false),
              rendu: (_, r) => r['na'] == null
                  ? const Text('à valider', style: TextStyle(fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic, color: JetonsShell.danger600))
                  : Text(money(r['na'], avecDevise: false), style: const TextStyle(fontSize: 14, height: 20 / 14, color: JetonsShell.slate700))),
          ColonneTableau(
              cle: 'pa',
              libelle: 'Prix assuré',
              droite: true,
              valeur: (r) => r['pa'] ?? -1,
              texte: (r) => r['na'] == null
                  ? 'à valider'
                  : r['etatAssure'] == 'nc'
                      ? 'NON COUVERT'
                      : r['etatAssure'] == 'unique'
                          ? 'prix unique'
                          : r['pa'] == null
                              ? 'à valider'
                              : money(r['pa'], avecDevise: false)),
          ColonneTableau(
              cle: 'etat',
              libelle: 'État',
              texte: (r) => '${r['etat']}',
              rendu: (_, r) => BadgeSigh('${r['etat']}',
                  ton: switch (r['etat']) { 'En vigueur' => TonSigh.succes, 'Provisoire' => TonSigh.attention, _ => TonSigh.danger })),
          ColonneTableau(cle: 'depuis', libelle: 'En vigueur depuis', texte: (r) => r['depuis'] == null ? '—' : dateFR(DateTime.parse('${r['depuis']}'))),
        ],
        actionsLigne: (ctx, r) => [
          // La commande d'écriture est ABSENTE sans le geste (jamais grisée).
          if (peutProposer)
            BoutonIcone(key: Key('tarifs-consultation:prix:${r['id']}'), icone: LucideIcons.tag, libelle: 'Proposer / Modifier le prix', onPressed: () => _proposer(r['type'] as TypeConsultation)),
        ],
      ),
    ]);
  }
}
