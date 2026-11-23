import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show ventCodeAutres, ventLibelle, ventRegleCloisonnement, ventSeuilPetitEffectif, mobFormaterIndicateur;

/// LES VENTILATIONS NON NOMINATIVES (Direction, 23/11/2026, ADR-0007 amendé) : recettes par mode de paiement et par catégorie, fréquentation par service, créances par tranche, stocks critiques par
/// catégorie. Ce que la mère a joint au message, jamais recalculé ici. Aucun effectif inférieur à [ventSeuilPetitEffectif] n'est affiché : une ligne masquée le dit (« masqué : effectif inférieur à 5 »),
/// elle n'est ni un zéro ni une valeur.

const String _masque = 'masqué : effectif inférieur à $ventSeuilPetitEffectif';

/// La phrase qui dit la règle, sous chaque bloc.
Widget notePetitsEffectifs(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Text('Aucun effectif inférieur à $ventSeuilPetitEffectif n’est affiché ($ventRegleCloisonnement) : les petites lignes sont regroupées dans « ${ventLibelle(ventCodeAutres)} », masquées si elles restent sous le seuil.',
          key: const Key('note-petits-effectifs'), style: Theme.of(context).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
    );

List<Map<String, Object?>> _lignes(Object? l) => l is List ? [for (final x in l) if (x is Map) x.cast<String, Object?>()] : const [];

Widget _ligne(BuildContext context, String cle, Map<String, Object?> x, {bool montant = false}) {
  final t = Theme.of(context).textTheme;
  final nb = x['nb'] as int?;
  final m = x['montant'] as int?;
  final masque = nb == null;
  return ListTile(
    dense: true,
    key: Key('$cle-${x['code']}'),
    title: Text(ventLibelle('${x['code']}')),
    trailing: Text(
      masque ? _masque : (montant ? '${mobFormaterIndicateur(m, 'fcfa')} · $nb' : '$nb'),
      key: Key('$cle-${x['code']}-valeur'),
      style: t.bodyMedium?.copyWith(fontStyle: masque ? FontStyle.italic : null),
    ),
  );
}

Widget _bloc(BuildContext context, String cle, String titre, List<Widget> lignes, {String? vide}) => Card(
      key: Key('ventilation-$cle'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 4), child: Text(titre, style: Theme.of(context).textTheme.titleSmall)),
          if (lignes.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(vide ?? 'Rien à signaler sur la période.', style: Theme.of(context).textTheme.bodySmall)) else ...lignes,
        ]),
      ),
    );

Widget _indisponible(BuildContext context, String cle, String titre) => _bloc(context, cle, titre, const [], vide: 'non disponible');

/// Les recettes (modes de paiement et catégories) sur 7 ou 30 jours, et les créances par tranche : pour le tableau de bord.
class VentilationsFinance extends StatefulWidget {
  const VentilationsFinance({super.key, required this.ventilations});
  final Map<String, Object?>? ventilations;

  @override
  State<VentilationsFinance> createState() => _EtatFinance();
}

class _EtatFinance extends State<VentilationsFinance> {
  String _periode = 'j30';

  @override
  Widget build(BuildContext context) {
    final v = widget.ventilations;
    if (v == null) return const SizedBox.shrink();
    final recettes = (v['recettes'] is Map ? (v['recettes'] as Map)[_periode] : null) as Map?;
    final jours = _periode == 'j7' ? '7 jours' : '30 jours';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Row(children: [
          Expanded(child: Text('Ventilations', style: Theme.of(context).textTheme.titleMedium)),
          SegmentedButton<String>(
            key: const Key('periode-ventilations'),
            segments: const [ButtonSegment(value: 'j7', label: Text('7 jours')), ButtonSegment(value: 'j30', label: Text('30 jours'))],
            selected: {_periode},
            onSelectionChanged: (s) => setState(() => _periode = s.first),
          ),
        ]),
      ),
      if (recettes == null)
        _indisponible(context, 'recettes-modes', 'Recettes par mode de paiement ($jours)')
      else ...[
        _bloc(context, 'recettes-modes', 'Recettes par mode de paiement ($jours)', [for (final x in _lignes(recettes['modes'])) _ligne(context, 'mode', x, montant: true)]),
        _bloc(context, 'recettes-categories', 'Recettes par catégorie ($jours)', [for (final x in _lignes(recettes['categories'])) _ligne(context, 'categorie', x, montant: true)]),
      ],
      v['creances'] == null
          ? _indisponible(context, 'creances', 'Créances par tranche d’ancienneté')
          : _bloc(context, 'creances', 'Créances par tranche d’ancienneté', [for (final x in _lignes(v['creances'])) _ligne(context, 'tranche', x, montant: true)], vide: 'Aucune créance.'),
      notePetitsEffectifs(context),
    ]);
  }
}

/// La fréquentation par service (7 ou 30 jours) et les stocks critiques par catégorie (comptes seulement) : pour « Pilotage & analyse ».
class VentilationsActivite extends StatefulWidget {
  const VentilationsActivite({super.key, required this.ventilations});
  final Map<String, Object?>? ventilations;

  @override
  State<VentilationsActivite> createState() => _EtatActivite();
}

class _EtatActivite extends State<VentilationsActivite> {
  String _periode = 'j30';

  @override
  Widget build(BuildContext context) {
    final v = widget.ventilations;
    if (v == null) return const SizedBox.shrink();
    final jours = _periode == 'j7' ? '7 jours' : '30 jours';
    final freq = v['frequentation'] is Map ? (v['frequentation'] as Map)[_periode] : null;
    final stocks = v['stocks_critiques'];
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Row(children: [
          Expanded(child: Text('Ventilations', style: t.titleMedium)),
          SegmentedButton<String>(
            key: const Key('periode-ventilations'),
            segments: const [ButtonSegment(value: 'j7', label: Text('7 jours')), ButtonSegment(value: 'j30', label: Text('30 jours'))],
            selected: {_periode},
            onSelectionChanged: (s) => setState(() => _periode = s.first),
          ),
        ]),
      ),
      freq == null
          ? _indisponible(context, 'frequentation', 'Fréquentation par service ($jours)')
          : _bloc(context, 'frequentation', 'Fréquentation par service ($jours)', [for (final x in _lignes(freq)) _ligne(context, 'service', x)]),
      stocks == null
          ? _indisponible(context, 'stocks', 'Stocks critiques par catégorie')
          : _bloc(context, 'stocks', 'Stocks critiques par catégorie (nombre d’articles ou de lots)', [
              for (final x in _lignes(stocks))
                ListTile(
                  dense: true,
                  key: Key('stock-${x['code']}'),
                  title: Text(ventLibelle('${x['code']}')),
                  subtitle: Text(
                    'Sous leur seuil : ${_n(x['sous_seuil'])} · Proches de la péremption : ${_n(x['proches_peremption'])} · Périmés : ${_n(x['perimes'])}',
                    key: Key('stock-${x['code']}-valeur'),
                  ),
                )
            ], vide: 'Aucun stock critique.'),
      notePetitsEffectifs(context),
    ]);
  }

  String _n(Object? v) => v is int ? '$v' : 'masqué (< $ventSeuilPetitEffectif)';
}
