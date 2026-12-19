import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';

/// Poste d'imagerie médicale (M2) : ce que partagent le registre des demandes, le poste et la galerie des clichés.

/// `U.badge(label, tone)` : les tons de la maquette (`success`, `warning`, `info`, `navy`, `neutral`) → ceux du kit.
TonSigh tonImagerie(String ton) => switch (ton) {
      'success' => TonSigh.succes,
      'warning' => TonSigh.attention,
      'info' => TonSigh.info,
      'navy' => TonSigh.navy,
      'danger' => TonSigh.danger,
      _ => TonSigh.neutre,
    };

/// Le pictogramme Lucide d'une modalité (`icone` de `D.IMAGERIE.MODALITES`).
IconData iconeModalite(String nom) => switch (nom) {
      'bone' => LucideIcons.bone,
      'ribbon' => LucideIcons.ribbon,
      'radiation' => LucideIcons.radiation,
      'magnet' => LucideIcons.magnet,
      _ => LucideIcons.scanLine,
    };

const styleMono = TextStyle(
    fontFamily: 'LiberationMono', fontSize: 12, color: JetonsShell.slate700);

String texteDate(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '' : dateFR(d.toLocal());
}

num nombreImg(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

/// Le catalogue d'examens (`examensImagerie`), tel que le magasin le tient.
List<Fiche> catalogueExamens(Magasin m) =>
    m.collection('examensImagerie').actives;

/// L'écran où le catalogue de l'imagerie se crée et s'importe (« Configuration > Imagerie »).
const ecranCatalogueImagerie = 'cfg-imagerie-catalogue';

/// Le refus NOMMÉ d'un catalogue vide (Direction, 06/12/2026 : la liste « Examen » s'affichait vide, sans rien dire). [modalite] : le libellé de la modalité, ou `null` pour le
/// catalogue entier. Le sigle (« IRM ») garde ses capitales.
String messageCatalogueImagerieVide([String? modalite]) {
  final n = (modalite ?? '').split(' — ').first.trim();
  final nom = n.isEmpty ? 'd’imagerie' : 'de ${n == n.toUpperCase() ? n : n.toLowerCase()}';
  return 'Aucun examen $nom au catalogue : créez-les ou importez-les dans Configuration > Imagerie.';
}

/// L'avis posé À LA PLACE d'une liste d'examens muette : il dit ce qui manque et où le corriger, avec le lien vers l'écran (ABSENT pour un profil auquel cet écran est fermé).
class AvisCatalogueImagerieVide extends StatelessWidget {
  const AvisCatalogueImagerieVide({super.key, required this.contexte, this.modalite, this.avantOuverture});
  final ContexteEcran contexte;
  final String? modalite;

  /// Ce qui doit se fermer avant de changer d'écran (la modale qui porte l'avis).
  final VoidCallback? avantOuverture;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        KeyedSubtree(
            key: const Key('img:catalogue-vide'),
            child: NoteSigh(messageCatalogueImagerieVide(modalite), ton: TonSigh.attention, icone: LucideIcons.triangleAlert)),
        if (contexte.ouvre?.call(ecranCatalogueImagerie) ?? true) ...[
          const SizedBox(height: 12),
          BoutonSigh(
              key: const Key('img:ouvrir-catalogue'),
              libelle: 'Ouvrir Configuration > Imagerie',
              icone: LucideIcons.settings,
              variante: VarianteBouton.secondaire,
              taille: TailleBouton.sm,
              onPressed: () {
                avantOuverture?.call();
                contexte.aller(ecranCatalogueImagerie);
              }),
        ],
      ]);
}

/// `optionsPatients()` : `code — nom prénom`, triés par code (tri naturel de la maquette).
List<OptionChamp> optionsPatientsImagerie(Magasin m) => [
      for (final p in trierPar(m.collection('patients').actives, (p) => p['code']))
        OptionChamp('${p['code']}', '${p['code']} — ${p['nom']} ${p['prenom']}')
    ];

/// `D.tarifPrix(code, assure)` : le prix d'un examen d'imagerie est celui de la version EN VIGUEUR à [date], la date de la PIÈCE (jamais l'horloge au moment du calcul) ; la
/// colonne est décidée par la validité de la carte à cette même date (RG-09, passée par le domaine). Le référentiel de prix est la seule source (PRD-TARIFS, lot T6). Aucun
/// prix n'est inventé : sans ligne de grille, le code est ABSENT et la demande est refusée en le nommant.
PrixImagerie Function(String code, bool assure) prixDepuisMagasin(Magasin m, DateTime date) {
  final examens = catalogueExamens(m);
  return (code, assure) {
    final ex = examens.where((x) => x['code'] == code).firstOrNull;
    final cle = '${(ex?['tarifCode'] ?? '') == '' ? code : ex!['tarifCode']}';
    final r = TarifsPoste.prixGrille(m, cle, aujourdhui: date, date: date, assure: assure);
    return PrixImagerie(r.montant, r.motif);
  };
}

int _serie = 0;

/// Un identifiant `<PREFIXE><horodatage><rang>` unique pour une fiche créée par la fabrique d'ouverture.
String nouvelIdImagerie(String prefixe) =>
    '$prefixe${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(_serie++).toRadixString(36)}';

/// LE FILTRE DE PÉRIODE des tableaux et de la galerie d'imagerie (Direction, 06/12/2026) : la date LOCALE de la fiche comparée au jour du poste.
const plagesCalendrierImagerie = [
  OptionChamp('jour', 'Aujourd’hui'),
  OptionChamp('semaine', 'Cette semaine'),
  OptionChamp('mois', 'Ce mois-ci'),
  OptionChamp('moisPrecedent', 'Mois précédent'),
  OptionChamp('annee', 'Cette année'),
];

/// La fiche datée [date] tombe-t-elle dans la [periode] (`plagesCalendrierImagerie`) vue du jour [aujourdhui] ? Une date illisible n'y tombe jamais.
bool dansPeriodeImagerie(Object? date, String periode, DateTime aujourdhui) {
  final d = DateTime.tryParse('${date ?? ''}')?.toLocal();
  if (d == null) return false;
  final j = DateTime(d.year, d.month, d.day);
  final a = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);
  return switch (periode) {
    'jour' => j == a,
    // La semaine du poste commence le lundi (`DateTime.monday`).
    'semaine' => !j.isAfter(a) && !j.isBefore(a.subtract(Duration(days: a.weekday - DateTime.monday))),
    'mois' => j.year == a.year && j.month == a.month,
    'moisPrecedent' => () {
        final p = DateTime(a.year, a.month - 1, 1);
        return j.year == p.year && j.month == p.month;
      }(),
    'annee' => j.year == a.year,
    _ => true,
  };
}
