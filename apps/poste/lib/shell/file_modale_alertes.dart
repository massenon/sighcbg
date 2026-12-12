import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/jetons_shell.dart';
import '../kit/badge.dart';
import '../kit/bouton.dart';
import '../kit/modale.dart';
import '../kit/ton.dart';
import 'centre_notifications.dart';

/// Une notification reçue, avec l'heure où le poste l'a reçue.
class AlerteRecue {
  const AlerteRecue(this.alerte, this.recueLe);
  final AlerteNotif alerte;
  final DateTime recueLe;
}

/// Quel événement de la matrice « Notifications » (`notificationsCanaux`) correspond à une source d'alerte. Une source absente de cette table n'a pas de
/// case dans la matrice : elle n'est jamais filtrée par elle.
const _evenementDeSource = <String, String>{
  'stock_seuil': 'rupture',
  'lots_peremption': 'peremption',
  'mecef_rejet': 'mecef',
  'a_valider_besoins': 'commande',
};

/// LA FILE DES MODALES D'ALERTE (Direction, 23/11/2026) : « le son doit s'accompagner d'une modale de notification, même si l'écran est verrouillé ; au
/// déverrouillage, la modale de notifications s'affiche automatiquement ».
///
/// Elle ne décide d'aucune alerte et ne sonne pas : le service de sonorisation lui DONNE les alertes qu'il vient de sonner (une fois chacune), le centre de
/// notifications reste la seule source de routage (droits du rôle, activités fermées, acquittements). Elle tient :
///  - la FILE : plusieurs alertes = UNE modale à liste, jamais dix modales empilées ;
///  - le VERROU : sous l'écran verrouillé, la modale ne dit que le NOMBRE (RG-13 : rien de nominatif sur un écran verrouillé) ;
///  - « À MONTRER » : vrai quand une alerte nouvelle attend d'être vue, ou au déverrouillage s'il en reste ; la coque ouvre alors la modale.
class FileModaleAlertes extends ChangeNotifier {
  FileModaleAlertes(this.centre, {DateTime Function()? horloge}) : _horloge = horloge ?? DateTime.now;
  final CentreNotifications centre;
  final DateTime Function() _horloge;
  final Map<String, AlerteRecue> _file = {};
  final Set<String> _annoncees = {};
  bool _verrouille = false;
  bool _aMontrer = false;

  bool get verrouille => _verrouille;
  bool get aMontrer => _aMontrer;

  /// Les notifications non lues de la file : encore routées pour ce rôle et non acquittées (une alerte réglée ou acquittée ailleurs sort d'elle-même).
  List<AlerteRecue> get nonLues {
    final vivantes = {for (final a in centre.collecter(detaille: true)) if (!a.acquittee) a.cle: a};
    return [
      for (final e in _file.entries)
        if (vivantes.containsKey(e.key)) AlerteRecue(vivantes[e.key]!, e.value.recueLe)
    ]..sort((a, b) {
        final r = rangPriorite(a.alerte.priorite).compareTo(rangPriorite(b.alerte.priorite));
        return r != 0 ? r : b.recueLe.compareTo(a.recueLe);
      });
  }

  Map<String, Object?> _lire(String id) {
    final f = centre.magasin.collection('reglages').actives.where((x) => x['id'] == id).firstOrNull;
    final v = f?['valeur'];
    return v is Map ? v.cast<String, Object?>() : const {};
  }

  /// Cette notification de poste a-t-elle été provoquée, sur ce poste, par la personne connectée elle-même ? Elle n'ouvre alors NI modale NI blocage d'écran
  /// (le son peut jouer) : la modale annonce ce qui arrive d'ailleurs, pas l'écho d'un geste qu'on vient de faire.
  bool _provoqueeParMoi(AlerteNotif a) {
    if (!a.cle.startsWith('notif:')) return false;
    final auteur = centre.magasin.collection('notifications').auteursLocaux[a.cle.substring('notif:'.length)];
    return auteur != null && auteur == centre.magasin.cleActeur;
  }

  /// L'alerte a-t-elle droit à une modale ? Le réglage « Notifications visuelles » la gouverne, puis la case « application » de son événement.
  bool _autorisee(AlerteNotif a) {
    if (cfbParamsNotif(_lire('notificationsSon'))['visuel'] == false) return false;
    final evt = _evenementDeSource[a.source];
    if (evt == null) return true;
    final canaux = _lire('notificationsCanaux');
    final n = cfbNotifications.where((x) => x.id == evt).firstOrNull;
    return n == null ? true : cfbCanaux(n, canaux.isEmpty ? null : canaux)['app'] == true;
  }

  /// Le service de sonorisation vient de sonner pour ces alertes : chacune entre dans la file UNE seule fois (tant qu'elle dure, elle ne revient pas).
  void annoncer(List<AlerteNotif> nouvelles) {
    var ajout = false;
    for (final a in nouvelles) {
      if (_annoncees.contains(a.cle)) continue;
      _annoncees.add(a.cle);
      if (_provoqueeParMoi(a) || !_autorisee(a)) continue;
      _file[a.cle] = AlerteRecue(a, _horloge());
      ajout = true;
    }
    // Une alerte réglée n'est plus « annoncée » : si sa cause revient, elle reparle.
    final presentes = {for (final a in centre.collecter(detaille: true)) a.cle};
    _annoncees.removeWhere((c) => !presentes.contains(c));
    if (ajout) {
      _aMontrer = true;
      notifyListeners();
    }
  }

  /// L'écran se verrouille ou se déverrouille. Au déverrouillage, s'il reste des notifications non lues, la modale est à montrer (sans condition de nouveauté).
  void poserVerrou(bool verrouille) {
    if (_verrouille == verrouille) return;
    _verrouille = verrouille;
    if (!verrouille && nonLues.isNotEmpty) _aMontrer = true;
    notifyListeners();
  }

  /// La coque a ouvert la modale.
  void marquerMontree() => _aMontrer = false;

  /// « Plus tard » : la file se vide, les alertes restent à la cloche.
  void plusTard() {
    _file.clear();
    _aMontrer = false;
    notifyListeners();
  }

  /// Une alerte quitte la file (elle a été ouverte avec « Voir »).
  void retirer(String cle) {
    if (_file.remove(cle) != null) notifyListeners();
  }

  /// Nouvelle personne connectée : la file de la précédente est jetée, et ce qui attend déjà est dit par « À votre arrivée », pas par une modale d'alerte.
  void reinitialiser() {
    _file.clear();
    _annoncees
      ..clear()
      ..addAll(centre.collecter(detaille: true).map((a) => a.cle));
    _aMontrer = false;
    notifyListeners();
  }

  /// Le texte neutre d'un écran verrouillé : un nombre, aucune donnée.
  static String texteNeutre(int n) => n == 1 ? '1 nouvelle notification' : '$n nouvelles notifications';
}

TonSigh _ton(String priorite) => switch (priorite) { 'critique' => TonSigh.danger, 'important' => TonSigh.attention, _ => TonSigh.info };

String _heure(DateTime d) => '${d.hour.toString().padLeft(2, '0')} h ${d.minute.toString().padLeft(2, '0')}';

/// Ouvre la modale de notification. Une seule à la fois : elle suit la file (une alerte qui arrive s'y ajoute ; la file vide, elle se ferme ; verrouillée,
/// elle passe au texte neutre d'elle-même et reprend son détail au déverrouillage).
Future<void> ouvrirModaleAlertes(
  BuildContext context, {
  required FileModaleAlertes file,
  required void Function(String ecran) aller,
}) {
  return afficherModale<void>(context,
      titre: 'Nouvelles notifications',
      fermetureParFond: false,
      // Elle reste par-dessus l'écran verrouillé (Direction, 23/11/2026), au texte neutre : le verrouillage ne la ferme pas.
      survitAuVerrou: true,
      corps: _CorpsModaleAlertes(file: file, aller: (e) {
        Navigator.of(context, rootNavigator: true).pop();
        aller(e);
      }),
      pied: (fermer) => [
            ListenableBuilder(
                listenable: file,
                builder: (_, __) => BoutonSigh(
                    key: Key(file.verrouille ? 'alertes-fermer' : 'alertes-plus-tard'),
                    libelle: file.verrouille ? 'Fermer' : 'Plus tard',
                    variante: VarianteBouton.secondaire,
                    onPressed: () {
                      if (!file.verrouille) file.plusTard();
                      fermer();
                    })),
          ]);
}

class _CorpsModaleAlertes extends StatefulWidget {
  const _CorpsModaleAlertes({required this.file, required this.aller});
  final FileModaleAlertes file;
  final void Function(String ecran) aller;

  @override
  State<_CorpsModaleAlertes> createState() => _CorpsModaleAlertesState();
}

class _CorpsModaleAlertesState extends State<_CorpsModaleAlertes> {
  bool _fermetureDemandee = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([widget.file, widget.file.centre]),
      builder: (context, _) {
        final liste = widget.file.nonLues;
        if (liste.isEmpty && !_fermetureDemandee) {
          // La file est vide (tout acquitté, vu ou réglé) : la modale se ferme, elle ne reste pas vide et muette.
          _fermetureDemandee = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.of(context, rootNavigator: true).maybePop();
          });
        }
        if (widget.file.verrouille) {
          // RG-13 : un écran verrouillé peut être lu par-dessus l'épaule. Le NOMBRE seul, jamais un titre, un nom ou un détail.
          return Row(key: const Key('alertes-neutre'), children: [
            const Icon(LucideIcons.bellRing, size: 20, color: JetonsShell.navy700),
            const SizedBox(width: 12),
            Expanded(
                child: Text(FileModaleAlertes.texteNeutre(liste.length),
                    style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, fontWeight: FontWeight.w500))),
          ]);
        }
        return Column(key: const Key('alertes-liste'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final r in liste) _ligne(r)]);
      });

  Widget _ligne(AlerteRecue r) {
    final n = r.alerte;
    final ton = _ton(n.priorite);
    return Container(
      key: Key('alerte-ligne:${n.cle}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: JetonsShell.slate200), borderRadius: BorderRadius.circular(8)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: ton.fond50, borderRadius: BorderRadius.circular(8)),
            child: Icon(LucideIcons.bellRing, size: 16, color: ton.icone600)),
        const SizedBox(width: 12),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(n.titre, style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, fontWeight: FontWeight.w500)),
          if (n.detail.isNotEmpty) Text(n.detail, style: const TextStyle(color: JetonsShell.slate500, fontSize: 12)),
          const SizedBox(height: 4),
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            BadgeSigh(libellePriorite(n.priorite), ton: ton),
            Text(_heure(r.recueLe), style: const TextStyle(color: JetonsShell.slate400, fontSize: 11)),
            Text(n.domaine, style: const TextStyle(color: JetonsShell.slate400, fontSize: 11)),
          ]),
        ])),
        const SizedBox(width: 8),
        SizedBox(
            width: 92,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (n.lien != null)
                BoutonSigh(
                    key: Key('alerte-voir:${n.cle}'),
                    libelle: 'Voir',
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () {
                      widget.file.retirer(n.cle);
                      preparerVoir(n);
                      widget.aller(n.lien!);
                    }),
              const SizedBox(height: 4),
              BoutonSigh(
                  key: Key('alerte-acquitter:${n.cle}'),
                  libelle: 'Acquitter',
                  taille: TailleBouton.sm,
                  variante: VarianteBouton.fantome,
                  onPressed: () => widget.file.centre.acquitter(n)),
            ])),
      ]),
    );
  }
}
