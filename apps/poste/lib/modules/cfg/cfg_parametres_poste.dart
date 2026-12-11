import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/peripheriques_poste.dart';
import '../../core/service_installation.dart';
import '../../core/affichage_poste.dart';
import '../../core/service_parametres.dart';
import '../../donnees/maj_poste.dart';
import '../../donnees/mecef_poste.dart';
import '../../donnees/surcharges_poste.dart';
import '../../donnees/verrou_secours_poste.dart';
import '../../kit/kit.dart';
import '../auth/acc_registre_sessions.dart' show RegistreSessions;
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../../shell/reglage_affichage.dart';
import 'cfg_base_portable.dart';

/// `cfg-parametres-poste` — « Paramètres de ce poste » (Direction, 01/12/2026) : l'écran MINIMALISTE d'un poste FILEUL. Il ne montre que ce qui est LOCAL au poste et réglable par lui,
/// sans toucher à la configuration de la clinique, tenue par la mère (les écrans de la configuration restent « Réglé sur la mère », en lecture seule sur un fileul rattaché).
///
/// Ce qui s'y règle, et qui le règle (une commande interdite est ABSENTE, jamais grisée ; le moteur refait chaque contrôle et refuse en nommant) :
///  * MON COMPTE — tout agent connecté : changer son mot de passe (l'écran d'accès `auth-reset`, ouvert à tous les profils ; le haché remonte à la mère par la synchronisation) ;
///  * CE POSTE — la désignation de POSTE DE SECOURS (donnée locale, `ParametresPoste.posteSecours`), sous le geste `reglage_verrou_secours` ;
///  * SAUVEGARDE ET MISE À JOUR — l'export complet de la base de ce poste (qui porte sa file de saisies non confirmées), l'import dans un magasin neuf et la préparation d'une mise à jour :
///    le panneau « Export, import et mise à jour » lui-même, sous ses gestes (`base_exporter`, `base_importer`, `lancer_mise_a_jour`), absent sans eux. Sans eux, la SEULE carte
///    « Préparer la mise à jour » reste offerte à l'agent du poste (attribué, ou tout agent d'un poste partagé ; Direction, 08/12/2026, `majControlerPreparation`).
///  * RÉGLAGES PROPRES À CE POSTE (Direction, 01/12/2026) — le délai de verrou d'un poste ordinaire, celui d'un poste de secours et l'imprimante de caisse (modèle, largeur, interface,
///    intégrée) : la valeur de la CLINIQUE est montrée, et le poste peut poser une valeur PROPRE qui prime pour lui seul et ne remonte jamais (`SurchargesPoste`), ou la retirer. Sous le
///    geste qui règle ce réglage aujourd'hui (`reglage_verrou_secours`, `reglage_imprimante_caisse`) ou `systeme_administrer` ; journalisé (RG-12) ;
///  * AFFICHAGE DE CE POSTE — tout agent connecté : taille de l'interface et thème (`AffichagePoste`, local, jamais synchronisé).
/// Ce qui s'y LIT seulement : le nom du poste et la liaison avec la mère (adresse, relais : fixés au rattachement par le code d'appairage, ils ne se modifient pas ici).
/// IMPRIMANTE A4 ET DOUCHETTE (finitions du 07/12/2026) : l'imprimante A4 se choisit parmi celles du système (défaut : celle du système), la douchette se règle (préfixe, suffixe) et
/// se teste ; réglages propres au poste, versionnés par date (`PeripheriquesPoste`).
///
/// Sur la MÈRE, l'écran n'est pas offert (la coque le retire de sa navigation) : la mère a les écrans complets. Ouvert par adresse, il y renvoie.
class EcranParametresPosteFileul extends StatelessWidget with EcranMaquette {
  const EcranParametresPosteFileul({super.key, this.estMere = false});
  final bool estMere;

  @override
  String get titre => 'Paramètres de ce poste';

  @override
  String get description => 'Ce que ce poste règle lui-même, sans toucher à la configuration de la clinique tenue par la mère.';

  @override
  String get regle =>
      'La configuration de la clinique (tarifs, droits, numérotation, fiscalité…) se règle sur la mère et se reprend ici. Cet écran ne porte que ce qui appartient à ce poste : ses valeurs propres (délais de verrou, imprimante de caisse) priment pour lui seul et ne remontent jamais ; chaque commande suit le droit de son geste et se journalise.';

  static bool _ouvre(ContexteEcran c, String id) => c.ouvre?.call(id) ?? (c.donnees?.matrice.peutVoir(c.role, id) ?? false);

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (estMere) return _surLaMere(c);
    final installation = ServiceInstallation.de(c.magasin);
    return ListenableBuilder(
        listenable: installation,
        builder: (context, _) {
          final peutBase = gestePeutEcran(c, gesteBaseExporter) || gestePeutEcran(c, gesteBaseImporter) || gestePeutEcran(c, gesteLancerMiseAJour);
          return Column(key: const Key('parametres-poste'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _MonCompte(c: c),
            const SizedBox(height: 16),
            _CePoste(c: c, installation: installation),
            const SizedBox(height: 16),
            _Liaison(c: c, installation: installation),
            const SizedBox(height: 16),
            _Impression(c: c),
            const SizedBox(height: 16),
            _Peripheriques(c: c),
            const SizedBox(height: 16),
            _ReglagesPropres(c: c),
            const SizedBox(height: 16),
            CarteSigh(key: const Key('parametres-poste:affichage'), titre: 'Affichage de ce poste', child: ReglageAffichage(affichage: AffichagePoste.de(c.magasin))),
            if (peutBase) ...[
              const SizedBox(height: 16),
              const CarteSigh(key: Key('parametres-poste:base'), titre: 'Sauvegarde et mise à jour de ce poste', child: EcranBasePortable()),
            ] else if (ServiceMiseAJour.de(c.magasin)?.peutPreparer ?? false) ...[
              // Direction, 08/12/2026 : l'agent du poste (attribué, ou tout agent d'un poste partagé) prépare la mise à jour de SON poste, SANS le reste de l'export et de l'import.
              const SizedBox(height: 16),
              const CartePreparerMaj(key: Key('parametres-poste:preparer-maj')),
            ],
          ]);
        });
  }

  Widget _surLaMere(ContexteEcran c) => Column(key: const Key('parametres-poste:mere'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const NoteSigh('Ce poste est la mère : ses réglages sont aux écrans complets (« Ce poste », « Paramètres système », « Export, import et mise à jour »). Cet écran est celui des postes fileuls.',
            ton: TonSigh.info, icone: LucideIcons.server),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (id, libelle) in const [('cfg-poste', 'Ce poste'), ('cfg-systeme', 'Paramètres système'), ('cfg-base-portable', 'Export, import et mise à jour')])
            if (_ouvre(c, id)) BoutonSigh(libelle: libelle, icone: LucideIcons.arrowRight, variante: VarianteBouton.secondaire, onPressed: () => c.aller(id)),
        ]),
      ]);
}

class _MonCompte extends StatelessWidget {
  const _MonCompte({required this.c});
  final ContexteEcran c;
  @override
  Widget build(BuildContext context) => CarteSigh(
      key: const Key('parametres-poste:compte'),
      titre: 'Mon compte',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DescListeSigh([
          ('Agent connecté', acteur(c).nom),
          ('Profil', c.donnees?.matrice.libelle(c.role) ?? c.role),
        ]),
        const SizedBox(height: 12),
        Align(
            alignment: Alignment.centerLeft,
            child: BoutonSigh(
                key: const Key('parametres-poste:mot-de-passe'),
                libelle: 'Changer mon mot de passe',
                icone: LucideIcons.keyRound,
                variante: VarianteBouton.secondaire,
                onPressed: () => c.aller('auth-reset'))),
        const SizedBox(height: 6),
        const Text('Le mot de passe actuel est demandé ; seule son empreinte (hachée) part vers la mère à la synchronisation.',
            style: TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
      ]));
}

class _CePoste extends StatefulWidget {
  const _CePoste({required this.c, required this.installation});
  final ContexteEcran c;
  final ServiceInstallation installation;
  @override
  State<_CePoste> createState() => _EtatCePoste();
}

class _EtatCePoste extends State<_CePoste> {
  bool _occupe = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final p = widget.installation.parametres;
    final vs = VerrouSecoursPoste(c.magasin, auteur: () => acteur(c).nom, role: c.role, horloge: () => c.aujourdhui);
    final secours = vs.posteDeSecours();
    String ouTiret(String? v) => v == null || v.trim().isEmpty ? '—' : v.trim();
    return CarteSigh(
        key: const Key('parametres-poste:poste'),
        titre: 'Ce poste',
        actions: [
          // Le geste réservé du verrou de secours (origine : administrateur et Direction ; la fiche de rôle accorde ou retire). Absent sans lui.
          if (vs.peutRegler)
            BoutonSigh(
                key: const Key('parametres-poste:secours'),
                libelle: secours ? 'Retirer la désignation de poste de secours' : 'Désigner ce poste comme poste de secours',
                icone: LucideIcons.monitor,
                variante: VarianteBouton.secondaire,
                taille: TailleBouton.sm,
                onPressed: _occupe
                    ? null
                    : () async {
                        setState(() => _occupe = true);
                        final r = await vs.definirPoste(!secours);
                        if (!mounted) return;
                        setState(() => _occupe = false);
                        if (r['ok'] != true) {
                          ToastsSigh.afficher(this.context, '${r['motif']}', type: TypeToast.erreur, detail: '${r['geste']} (${r['code']})');
                          return;
                        }
                        RegistreSessions.de(c.magasin).appliquerDelaiVerrou?.call(Duration(minutes: vs.delaiOrdinaire()));
                        ToastsSigh.afficher(this.context, r['secours'] == true ? 'Ce poste est un poste de secours : verrou à ${r['delaiMinutes']} min.' : 'Ce poste est un poste ordinaire : verrou à ${r['delaiMinutes']} min.',
                            type: TypeToast.succes);
                      }),
        ],
        child: DescListeSigh([
          ('Étiquette du poste', ouTiret(c.magasin.etiquettePoste)),
          ('Nom du poste', ouTiret(p?.nomPoste)),
          ('Mode', widget.installation.rattache ? 'Poste fileul, rattaché à la mère' : 'Poste fileul, non rattaché (il travaille seul)'),
          ('Profil du poste', (p?.profilPoste ?? '').isEmpty ? 'Aucun (poste partagé)' : (c.donnees?.matrice.libelle(p!.profilPoste) ?? p!.profilPoste)),
          ('Utilisateur attribué', (p?.utilisateurPoste ?? '').isEmpty ? 'Aucun (poste partagé)' : p!.utilisateurPoste),
          ('Poste de secours', Text('${secours ? 'Oui' : 'Non'} — verrou de la session à ${vs.delaiPoste()} min', key: const Key('parametres-poste:secours-etat'))),
        ]));
  }
}

class _Liaison extends StatelessWidget {
  const _Liaison({required this.c, required this.installation});
  final ContexteEcran c;
  final ServiceInstallation installation;
  @override
  Widget build(BuildContext context) {
    final p = installation.parametres;
    final adresse = (p?.adresseMere ?? '').trim();
    final relais = (p?.relais ?? '').trim();
    return CarteSigh(
        key: const Key('parametres-poste:liaison'),
        titre: 'Liaison avec la mère',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Adresse de la mère', !installation.rattache ? 'Aucune : ce poste n’est rattaché à aucune mère' : (adresse.isEmpty ? 'Par le relais en ligne' : adresse)),
            ('Relais en ligne', relais.isEmpty ? '—' : relais),
          ]),
          const SizedBox(height: 8),
          const Text('L’adresse se fixe au rattachement, par le code d’appairage délivré par la mère : elle ne se modifie pas ici. Pour changer de mère, rattacher de nouveau ce poste.',
              style: TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
          if (EcranParametresPosteFileul._ouvre(c, 'cfg-synchronisation')) ...[
            const SizedBox(height: 12),
            Align(
                alignment: Alignment.centerLeft,
                child: BoutonSigh(
                    key: const Key('parametres-poste:synchronisation'),
                    libelle: 'État de la synchronisation',
                    icone: LucideIcons.refreshCw,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => c.aller('cfg-synchronisation'))),
          ],
        ]));
  }
}

class _Impression extends StatelessWidget {
  const _Impression({required this.c});
  final ContexteEcran c;
  @override
  Widget build(BuildContext context) {
    String ticket;
    try {
      ticket = imprimanteCaisseDuPoste(c.magasin, c.aujourdhui).resume;
      ticket += SurchargesPoste.reglages.any((r) => r.geste == gesteReglageImprimanteCaisse && SurchargesPoste.valeur(c.magasin, r.cle) != null)
          ? ' (valeurs propres à ce poste comprises, voir « Réglages propres à ce poste »)'
          : ' (réglage de la clinique, tenu par la mère)';
    } catch (_) {
      ticket = 'Imprimante de caisse : réglage de la clinique non lu.';
    }
    return CarteSigh(
        key: const Key('parametres-poste:impression'),
        titre: 'Impression',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Les pièces A4 et les PDF partent vers l’imprimante A4 choisie pour ce poste (« Imprimante A4 et douchette »), sinon vers l’imprimante par défaut du système.',
              style: TextStyle(fontSize: 13, color: JetonsShell.slate700)),
          const SizedBox(height: 6),
          Text('$ticket.', key: const Key('parametres-poste:ticket'), style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
          if (EcranParametresPosteFileul._ouvre(c, 'mecef-boitier')) ...[
            const SizedBox(height: 12),
            Align(
                alignment: Alignment.centerLeft,
                child: BoutonSigh(
                    key: const Key('parametres-poste:boitier'),
                    libelle: 'Boîtier de ce poste',
                    icone: LucideIcons.usb,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => c.aller('mecef-boitier'))),
          ],
        ]));
  }
}

/// L'IMPRIMANTE A4 ET LA DOUCHETTE DE CE POSTE (finitions du 07/12/2026) : l'imprimante se choisit parmi celles que le SYSTÈME déclare (`Get-Printer`, `lpstat` ; le paquet
/// `printing` n'est pas une dépendance du poste), la douchette se règle par son préfixe et son suffixe et se teste dans un champ. Réglages propres au poste, versionnés par date
/// (`PeripheriquesPoste`). Les commandes sont ABSENTES sans le geste de l'imprimante de caisse ou l'administration du système ; le test de lecture est ouvert à tous.
class _Peripheriques extends StatefulWidget {
  const _Peripheriques({required this.c});
  final ContexteEcran c;
  @override
  State<_Peripheriques> createState() => _EtatPeripheriques();
}

class _EtatPeripheriques extends State<_Peripheriques> {
  static const _petit = TextStyle(fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic, color: JetonsShell.slate500);
  List<String>? _imprimantes;
  final _lecture = TextEditingController();
  String? _resultat;
  bool _ok = false;

  @override
  void initState() {
    super.initState();
    PeripheriquesPoste.imprimantesSysteme().then((l) {
      if (mounted) setState(() => _imprimantes = l);
    });
  }

  @override
  void dispose() {
    _lecture.dispose();
    super.dispose();
  }

  bool get _peut => gestePeutEcran(widget.c, gesteReglageImprimanteCaisse) || gestePeutEcran(widget.c, gesteSystemeAdministrer);

  void _tester(String lu) {
    final r = PeripheriquesPoste.courant.reglages;
    final l = lireDouchette(lu, prefixe: r.prefixeDouchette, suffixe: r.suffixeDouchette);
    setState(() {
      _ok = l.refus == null;
      _resultat = l.refus == null ? 'Code lu : ${l.code}' : '${l.refus!.motif} ${l.refus!.geste} (${l.refus!.code})';
    });
  }

  void _regler(BuildContext context) {
    final p = PeripheriquesPoste.courant;
    final r = p.reglages;
    final imprimantes = _imprimantes ?? const <String>[];
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'imprimanteA4', libelle: 'Imprimante A4', type: TypeChamp.select, col: ColChamp.plein, options: [
        const OptionChamp('', '— Imprimante par défaut du système —'),
        for (final i in imprimantes) OptionChamp(i, i),
        if (r.imprimanteA4 != null && !imprimantes.contains(r.imprimanteA4)) OptionChamp(r.imprimanteA4!, '${r.imprimanteA4} (non déclarée par le système)'),
      ]),
      const ChampDef(nom: 'prefixe', libelle: 'Préfixe de la douchette', col: ColChamp.demi, aide: 'Caractères ajoutés AVANT le code par la douchette ; vide : aucun.'),
      const ChampDef(nom: 'suffixe', libelle: 'Suffixe de la douchette', col: ColChamp.demi, aide: 'Caractères ajoutés APRÈS le code (hors retour à la ligne) ; vide : aucun.'),
    ], {'imprimanteA4': r.imprimanteA4 ?? '', 'prefixe': r.prefixeDouchette, 'suffixe': r.suffixeDouchette});
    afficherModale<void>(context,
        titre: 'Imprimante A4 et douchette',
        taille: TailleModale.sm,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('parametres-poste:peripheriques:enregistrer'),
                  libelle: 'Enregistrer',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final n = ReglagesPeripheriques(
                        imprimanteA4: '${ctl['imprimanteA4'] ?? ''}'.trim().isEmpty ? null : '${ctl['imprimanteA4']}',
                        prefixeDouchette: '${ctl['prefixe'] ?? ''}',
                        suffixeDouchette: '${ctl['suffixe'] ?? ''}');
                    final echec = p.enregistrer(n, auteur: acteur(widget.c).nom);
                    widget.c.magasin.journaliser('Modification', 'CFG', 'Périphériques du poste', 'imprimante et douchette', r.versJson(), n.versJson());
                    fermer();
                    if (mounted) setState(() {});
                    ToastsSigh.afficher(context, 'Réglage de ce poste enregistré.', type: echec == null ? TypeToast.succes : TypeToast.attention, detail: echec ?? 'Une nouvelle version datée est ajoutée.');
                  }),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final r = PeripheriquesPoste.courant.reglages;
    final imprimantes = _imprimantes;
    return CarteSigh(
        key: const Key('parametres-poste:peripheriques'),
        titre: 'Imprimante A4 et douchette',
        actions: [
          if (_peut)
            BoutonSigh(
                key: const Key('parametres-poste:peripheriques:regler'),
                libelle: 'Régler',
                icone: LucideIcons.pencil,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () => _regler(context)),
        ],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            (
              'Imprimante A4',
              Wrap(spacing: 6, children: [
                Text(r.imprimanteA4 ?? 'Imprimante par défaut du système'),
                if (imprimantes != null && imprimantes.isEmpty) const Text('liste des imprimantes du système non disponible', style: _petit),
              ])
            ),
            ('Préfixe de la douchette', r.prefixeDouchette.isEmpty ? 'aucun' : r.prefixeDouchette),
            ('Suffixe de la douchette', r.suffixeDouchette.isEmpty ? 'aucun' : r.suffixeDouchette),
            ('Réglé le', PeripheriquesPoste.courant.versions.isEmpty ? 'jamais (défaut)' : '${PeripheriquesPoste.courant.versions.last['date']}'.substring(0, 10)),
          ]),
          const SizedBox(height: 12),
          TextField(
              key: const Key('parametres-poste:douchette:test'),
              controller: _lecture,
              decoration: const InputDecoration(labelText: 'Test de lecture : scanner un code ici', isDense: true, border: OutlineInputBorder()),
              onSubmitted: (v) {
                _tester(v);
                _lecture.clear();
              }),
          if (_resultat != null) ...[
            const SizedBox(height: 6),
            Text(_resultat!, key: const Key('parametres-poste:douchette:resultat'), style: TextStyle(fontSize: 12, height: 16 / 12, color: _ok ? JetonsShell.success700 : JetonsShell.danger700)),
          ],
        ]));
  }
}

/// RÉGLAGES PROPRES À CE POSTE (Direction, 01/12/2026) : pour chaque réglage de la liste fermée, la valeur de la CLINIQUE et celle de CE POSTE ; « Valeur propre » et « Suivre la clinique »
/// sont ABSENTS sans le droit (geste du réglage ou administration du système). Le moteur (`SurchargesPoste`) refait le contrôle et refuse en nommant ; chaque geste est journalisé.
class _ReglagesPropres extends StatelessWidget {
  const _ReglagesPropres({required this.c});
  final ContexteEcran c;

  static const _petit = TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500);
  static const _valeur = TextStyle(fontSize: 13, height: 18 / 13, color: JetonsShell.slate800);

  static String _unite(String cle) => cle == cleImprimanteLargeurPapier ? ' mm' : (cle == cleDelaiVerrouOrdinaire || cle == cleDelaiVerrouSecours ? ' min' : '');

  static String afficher(String cle, Object? v) {
    if (v == null) return '—';
    if (v is bool) return v ? 'Oui' : 'Non';
    final t = '$v'.trim();
    return t.isEmpty ? imprimanteARenseigner : '$t${_unite(cle)}';
  }

  /// La valeur de la CLINIQUE (registre des paramètres, politique de sécurité comprise pour le délai ordinaire), telle que ce poste la reçoit.
  static Object? clinique(ContexteEcran c, String cle) {
    final vs = VerrouSecoursPoste(c.magasin, auteur: () => acteur(c).nom, role: c.role, horloge: () => c.aujourdhui);
    final imp = imprimanteCaisseDeLaClinique(c.magasin, c.aujourdhui);
    if (cle == cleDelaiVerrouOrdinaire) return vs.delaiOrdinaireClinique();
    if (cle == cleDelaiVerrouSecours) return vs.delaiSecoursClinique();
    if (cle == cleImprimanteIntegree) return imp.integree;
    if (cle == cleImprimanteLargeurPapier) return imp.largeurMm;
    return '${serviceParametres(c.magasin, auteur: () => acteur(c).nom, horloge: () => c.aujourdhui).valeur(cle, parametreDateIso(c.aujourdhui)) ?? ''}';
  }

  @override
  Widget build(BuildContext context) {
    final sp = SurchargesPoste(c.magasin, role: c.role);
    return CarteSigh(
        key: const Key('parametres-poste:propres'),
        titre: 'Réglages propres à ce poste',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text(
              'Une valeur propre prime sur celle de la clinique POUR CE POSTE SEUL : elle reste sur cet ordinateur et ne remonte ni à la mère ni aux autres postes. Sans valeur propre, le poste suit la clinique.',
              style: _petit),
          const SizedBox(height: 8),
          for (final r in SurchargesPoste.reglages) ...[
            const Divider(height: 16, color: JetonsShell.slate200),
            Row(key: Key('propre:${r.cle}'), crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.libelle, style: const TextStyle(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: JetonsShell.slate800)),
                const SizedBox(height: 2),
                Text('Clinique : ${afficher(r.cle, clinique(c, r.cle))}', key: Key('propre:${r.cle}:clinique'), style: _valeur),
                Text(
                    SurchargesPoste.valeur(c.magasin, r.cle) == null
                        ? 'Ce poste : suit la clinique'
                        : 'Ce poste : ${afficher(r.cle, SurchargesPoste.valeur(c.magasin, r.cle))} (valeur propre)',
                    key: Key('propre:${r.cle}:poste'),
                    style: _valeur),
              ])),
              if (sp.peut(r.cle))
                Wrap(spacing: 6, runSpacing: 6, children: [
                  BoutonSigh(
                      key: Key('propre:${r.cle}:poser'),
                      libelle: 'Valeur propre',
                      icone: LucideIcons.pencil,
                      variante: VarianteBouton.secondaire,
                      taille: TailleBouton.sm,
                      onPressed: () => _poser(context, sp, r)),
                  if (SurchargesPoste.valeur(c.magasin, r.cle) != null)
                    BoutonSigh(
                        key: Key('propre:${r.cle}:retirer'),
                        libelle: 'Suivre la clinique',
                        icone: LucideIcons.undo2,
                        variante: VarianteBouton.secondaire,
                        taille: TailleBouton.sm,
                        onPressed: () async => _apres(context, await sp.retirer(r.cle), 'Ce poste suit de nouveau la clinique : ${r.libelle}.')),
                ]),
            ]),
          ],
        ]));
  }

  /// Après un geste : le verrou de la session ouverte suit aussitôt ; le refus est NOMMÉ.
  void _apres(BuildContext context, Map<String, Object?> r, String succes) {
    if (!context.mounted) return;
    if (r['ok'] != true) {
      ToastsSigh.afficher(context, '${r['motif']}', type: TypeToast.erreur, detail: '${r['geste']} (${r['code']})');
      return;
    }
    final vs = VerrouSecoursPoste(c.magasin, auteur: () => acteur(c).nom, role: c.role, horloge: () => c.aujourdhui);
    RegistreSessions.de(c.magasin).appliquerDelaiVerrou?.call(Duration(minutes: vs.delaiOrdinaireClinique()));
    ToastsSigh.afficher(context, succes, type: TypeToast.succes);
  }

  void _poser(BuildContext context, SurchargesPoste sp, ReglageSurchargeable r) {
    final actuelle = SurchargesPoste.valeur(c.magasin, r.cle) ?? clinique(c, r.cle);
    final champ = switch (r.type) {
      'booleen' => ChampDef(
          nom: 'valeur', libelle: r.libelle, type: TypeChamp.select, requis: true, col: ColChamp.plein, options: const [OptionChamp('oui', 'Oui'), OptionChamp('non', 'Non')]),
      'entier' => ChampDef(nom: 'valeur', libelle: r.libelle, type: TypeChamp.nombre, requis: true, col: ColChamp.plein, aide: 'Nombre entier de ${r.min} à ${r.max}.'),
      _ => ChampDef(nom: 'valeur', libelle: r.libelle, requis: true, col: ColChamp.plein, aide: 'De 1 à ${SurchargesPoste.longueurTexteMax} caractères.'),
    };
    final ctl = ControleurFormulaire([champ], {'valeur': r.type == 'booleen' ? (actuelle == true ? 'oui' : 'non') : '$actuelle'.trim()});
    afficherModale<void>(context,
        titre: 'Valeur propre à ce poste',
        sousTitre: 'Clinique : ${afficher(r.cle, clinique(c, r.cle))}',
        taille: TailleModale.md,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('propre:enregistrer'),
                  libelle: 'Enregistrer pour ce poste',
                  icone: LucideIcons.save,
                  onPressed: () async {
                    final v = ctl.valider();
                    if (v == null) return;
                    final saisie = r.type == 'booleen' ? v['valeur'] == 'oui' : v['valeur'];
                    final res = await sp.poser(r.cle, saisie);
                    if (res['ok'] == true) fermer();
                    if (context.mounted) _apres(context, res, 'Valeur propre à ce poste enregistrée : ${r.libelle}.');
                  }),
            ]);
  }
}
