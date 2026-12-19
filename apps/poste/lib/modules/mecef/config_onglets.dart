import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_installation.dart';
import '../../core/service_parametres.dart';
import '../../donnees/emecef_poste.dart' show testerConnexionEmecefDuPoste;
import '../../donnees/journal_fiscal_poste.dart';
import '../../donnees/mecef_poste.dart';
import '../../impression/identite_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../../sync/configuration_sync.dart' show ApplicateurConfiguration;
import '../m8/commun.dart' show lignesDe;
import 'gestes_fiscaux.dart';
import 'lecture_fiscale.dart';

/// LES ONGLETS de « Configuration fiscale » et la carte de « Boîtier de ce poste » (Direction, 06/12/2026). Tout ce qui se règle ici est un réglage de clinique DATÉ du registre
/// des paramètres (jamais une constante) ; ce qui ne se règle pas ici renvoie à l'écran qui le règle. Une valeur que le dispositif n'a pas rendue se dit « non rendue ».

String _t(Object? v) => '${v ?? ''}'.trim();

/// Les deux adresses de l'API e-MECeF gardées par la clinique : l'environnement d'ESSAI et la PRODUCTION. L'adresse EN SERVICE reste `mecef.emecef.adresseApi` : « Activer » y
/// recopie l'une des deux (une nouvelle version datée, journalisée).
const String cleAdresseApiEssai = 'mecef.emecef.adresseApiEssai';
const String cleAdresseApiProduction = 'mecef.emecef.adresseApiProduction';

/// Le dernier état du compte rendu par « Tester la configuration » pendant cette session (expiration du jeton, NIM) : en mémoire seulement, jamais écrit.
final ValueNotifier<StatutMecef?> dernierStatutEmecef = ValueNotifier<StatutMecef?>(null);

bool _peutRegler(ContexteEcran c) => !ServiceInstallation.de(c.magasin).rattache && c.droit.editer && gestePeutEcran(c, gesteReglageMecef);

void _refus(BuildContext context, String code, String motif, String geste) =>
    ToastsSigh.afficher(context, '$code : $motif', type: TypeToast.erreur, detail: geste, duree: const Duration(seconds: 9));

Widget _garde(ContexteEcran c, String quoi) => ServiceInstallation.de(c.magasin).rattache
    ? const NoteSigh(ApplicateurConfiguration.motifGarde, icone: LucideIcons.lock)
    : NoteSigh('$quoi par les rôles qui détiennent le droit « configuration MECeF ».', icone: LucideIcons.lock);

// --- Identité & en-tête ---------------------------------------------------------------------------------------------------------------------

/// « Identité & en-tête » : ce que le ticket et la facture normalisée impriment en tête, LU dans l'identité en vigueur. Rien ne se modifie ici.
class OngletIdentiteFiscale extends StatelessWidget {
  const OngletIdentiteFiscale({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: c.magasin.collection('identiteLegale'),
        builder: (context, _) {
          final i = identiteImprimeeDe(c.magasin, c.aujourdhui);
          String ou(String v) => v.trim().isEmpty ? 'à renseigner' : v.trim();
          return CarteSigh(
              key: const Key('mecef:onglet-identite'),
              titre: 'En-tête du ticket et de la facture normalisée',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DescListeSigh([
                  ('Dénomination', ou(i.nomCourt)),
                  ('Activité (sous-titre du ticket)', ou(i.activite)),
                  ('RCCM', ou(i.rccm)),
                  ('IFU', ou(i.ifu)),
                  ('Boîte postale', ou(i.bp)),
                  ('Téléphones', ou(i.telephones.join(' / '))),
                  ('Logo', IdentiteClinique.logo.trim().isEmpty ? 'non défini' : 'défini'),
                  ('Slogan', ou(IdentiteClinique.slogan)),
                  ('Formule d’arrêté', ou(i.formuleArrete)),
                  ('Formule du pied de ticket', ou(i.formulePolitesse)),
                ]),
                const SizedBox(height: 12),
                const NoteSigh('L’identité est versionnée par date : une pièce imprime celle qui était en vigueur à sa date. Elle se modifie à l’écran d’identité, jamais ici.',
                    icone: LucideIcons.info),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  BoutonSigh(
                      key: const Key('mecef:identite-modifier'),
                      libelle: 'Modifier l’identité et l’en-tête',
                      icone: LucideIcons.image,
                      onPressed: () => c.aller('cfg-branding')),
                  BoutonSigh(
                      libelle: 'Paramètres fiscaux (IFU / RCCM)', icone: LucideIcons.landmark, variante: VarianteBouton.secondaire, onPressed: () => c.aller('cfg-fiscalite')),
                ]),
              ]));
        });
  }
}

// --- API ----------------------------------------------------------------------------------------------------------------------------------

/// « API » : les deux adresses (essai, production) et celle qui est en service, les NIM connus, le secours hors ligne. [compte] est la carte du compte e-MECeF (jeton masqué).
class OngletApiFiscale extends StatefulWidget {
  const OngletApiFiscale({super.key, required this.compte});
  final Widget compte;

  @override
  State<OngletApiFiscale> createState() => _EtatOngletApi();
}

class _EtatOngletApi extends State<OngletApiFiscale> {
  ControleurFormulaire? _f;

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mag = c.magasin;
    final service = serviceParametres(mag, auteur: () => acteur(c).nom, horloge: () => c.aujourdhui);
    final peut = _peutRegler(c);
    // Chaque poste de caisse (fileul compris) transmet lui-même avec le jeton commun reçu de la mère : le détenteur du droit y teste la connexion de CE poste.
    final peutPoste = c.droit.editer && gestePeutEcran(c, gesteReglageMecef);
    return ListenableBuilder(
        listenable: Listenable.merge([mag.collection(parCollectionParametres), mag.collection('factures'), journalFiscal(mag)]),
        builder: (context, _) {
          final jour = parametreDateIso(c.aujourdhui);
          final livres = definitionDeParametre(cleAdresseApiEssai) != null && definitionDeParametre(cleAdresseApiProduction) != null;
          String lire(String cle) => livres || cle == mecefCleEmecefAdresseApi ? _t(service.valeur(cle, jour)) : '';
          final essai = lire(cleAdresseApiEssai), production = lire(cleAdresseApiProduction), enService = lire(mecefCleEmecefAdresseApi);
          final environnement = enService.isEmpty
              ? 'Aucune adresse en service'
              : (enService == production ? 'Production' : (enService == essai ? 'Essai' : 'Autre adresse (ni l’essai ni la production enregistrés)'));
          _f ??= ControleurFormulaire([
            const ChampDef(nom: 'essai', libelle: 'Adresse de l’environnement d’essai (https)', indicatif: 'à renseigner', col: ColChamp.plein),
            const ChampDef(nom: 'production', libelle: 'Adresse de la production (https)', indicatif: 'à renseigner', col: ColChamp.plein),
          ], {'essai': essai, 'production': production});

          bool regler(String cle, String valeur) {
            final r = service.regler(cle, valeur, jour, motif: 'Réglé à « Configuration fiscale › API ».');
            if (!r.ok) _refus(context, r.refus!.code, r.refus!.motif, r.refus!.geste);
            return r.ok;
          }

          void activer(String libelle, String adresse) {
            if (adresse.isEmpty) return _refus(context, mecefCodeAdresseInvalide, 'L’adresse de l’environnement « $libelle » n’est pas enregistrée.', 'La saisir puis l’enregistrer.');
            if (adresse == enService) {
              ToastsSigh.afficher(context, 'Environnement « $libelle » déjà en service.', type: TypeToast.info);
              return;
            }
            if (regler(mecefCleEmecefAdresseApi, adresse)) {
              ToastsSigh.afficher(context, 'Environnement « $libelle » en service.', type: TypeToast.succes, detail: 'Tester la configuration avant d’encaisser.');
            }
          }

          final nims = nimsConnus(mag);
          final attente = fileEnAttente(mag).length;
          // « TESTER LA CONNEXION » (10/12/2026) : statut puis informations de l'API e-MCF en service, avec l'IFU et le jeton COMMUNS de la clinique ; AUCUNE facture n'est envoyée.
          final testerConnexion = BoutonSigh(
              key: const Key('mecef:api-tester-connexion'),
              libelle: 'Tester la connexion',
              icone: LucideIcons.plugZap,
              variante: VarianteBouton.secondaire,
              onPressed: () async {
                final r = await testerConnexionEmecefDuPoste(mag, c.aujourdhui);
                dernierStatutEmecef.value = r.statut;
                if (!context.mounted) return;
                if (r.ok) {
                  ToastsSigh.afficher(context, 'Connexion réussie à l’API e-MECeF ($environnement).', type: TypeToast.succes, detail: r.compteRendu, duree: const Duration(seconds: 12));
                } else {
                  ToastsSigh.afficher(context, 'Échec de la connexion — ${r.refus!.code} : ${r.refus!.motif}',
                      type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 12));
                }
              });
          return Column(key: const Key('mecef:onglet-api'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CarteSigh(
                titre: 'Environnements de l’API e-MECeF',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  DescListeSigh([
                    ('Environnement en service', environnement),
                    ('Adresse en service', enService.isEmpty ? 'à renseigner' : enService),
                    ('Essai', essai.isEmpty ? 'à renseigner' : essai),
                    ('Production', production.isEmpty ? 'à renseigner' : production),
                  ]),
                  const SizedBox(height: 12),
                  if (!livres)
                    const NoteSigh('Les deux adresses ne sont pas encore au registre des paramètres de cette version : seule l’adresse en service se règle (carte « Compte e-MECeF »).',
                        ton: TonSigh.attention, icone: LucideIcons.triangleAlert)
                  else if (!peut)
                    _garde(c, 'Les adresses de l’API se règlent')
                  else ...[
                    FormulaireSigh(controleur: _f!),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      BoutonSigh(
                          key: const Key('mecef:api-enregistrer'),
                          libelle: 'Enregistrer les adresses',
                          icone: LucideIcons.save,
                          onPressed: () {
                            final v = _f!.valider();
                            if (v == null) return;
                            final e = _t(v['essai']), p = _t(v['production']);
                            for (final a in [e, p]) {
                              if (a.isNotEmpty && !mecefAdresseApiValide(a)) {
                                return _refus(context, mecefCodeAdresseInvalide, 'L’adresse de l’API doit être une adresse https, sans identifiant ni paramètre.', 'Corriger l’adresse.');
                              }
                            }
                            if (e != essai && !regler(cleAdresseApiEssai, e)) return;
                            if (p != production && !regler(cleAdresseApiProduction, p)) return;
                            ToastsSigh.afficher(context, e == essai && p == production ? 'Adresses inchangées.' : 'Adresses de l’API enregistrées.',
                                type: e == essai && p == production ? TypeToast.info : TypeToast.succes);
                          }),
                      BoutonSigh(
                          key: const Key('mecef:api-activer-essai'),
                          libelle: 'Activer l’essai',
                          icone: LucideIcons.flaskConical,
                          variante: VarianteBouton.secondaire,
                          onPressed: () => activer('Essai', essai)),
                      BoutonSigh(
                          key: const Key('mecef:api-activer-production'),
                          libelle: 'Activer la production',
                          icone: LucideIcons.rocket,
                          variante: VarianteBouton.secondaire,
                          onPressed: () => activer('Production', production)),
                      testerConnexion,
                    ]),
                  ],
                  // Sur un fileul (10/12/2026) : les adresses et le jeton sont ceux de la clinique, reçus de la mère ; la connexion se teste depuis CE poste.
                  if (livres && !peut && peutPoste) ...[const SizedBox(height: 8), Wrap(children: [testerConnexion])],
                ])),
            const SizedBox(height: 16),
            widget.compte,
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'NIM connus',
                child: nims.isEmpty
                    ? const Text('Aucun NIM n’a encore été rendu par le dispositif fiscal.', key: Key('mecef:nims-aucun'), style: TextStyle(color: JetonsShell.slate700, fontSize: 14))
                    : Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final x in nims) BadgeSigh(x == dernierNimConnu(mag) ? '$x — en service' : x, ton: x == dernierNimConnu(mag) ? TonSigh.succes : TonSigh.neutre)
                      ])),
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Secours hors ligne',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  DescListeSigh([
                    ('Comportement', 'Toujours en service : une vente encaissée sans réponse du dispositif reste une pro-forma, sans aucun code'),
                    ('Pièces en attente', nombre(attente)),
                  ]),
                  const SizedBox(height: 8),
                  const NoteSigh('Le secours ne se désactive pas : l’encaissement n’est jamais bloqué par la DGI. Les pièces en attente se retransmettent par « Relancer tout ».',
                      icone: LucideIcons.wifiOff),
                  const SizedBox(height: 8),
                  Align(alignment: Alignment.centerLeft, child: lienVers('Transmission & réponses', () => c.aller('mecef-transmission'))),
                ])),
          ]);
        });
  }
}

// --- Groupes de taxe ------------------------------------------------------------------------------------------------------------------------

/// « Groupes de taxe » : la correspondance catégorie de prestation → groupe de taxe (réglage `mecef.emecef.groupesTaxeParCategorie`). Une catégorie sans groupe prend le groupe
/// global. Les groupes offerts sont ceux du référentiel e-MCF en vigueur ; la correspondance reste « à valider ».
class OngletGroupesTaxe extends StatefulWidget {
  const OngletGroupesTaxe({super.key});

  @override
  State<OngletGroupesTaxe> createState() => _EtatOngletGroupes();
}

class _EtatOngletGroupes extends State<OngletGroupesTaxe> {
  ControleurFormulaire? _f;
  List<String> _categories = const [];

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  /// Les catégories à régler : celles déjà réglées et celles que les lignes des factures portent.
  List<String> _lireCategories(ContexteEcran c, Map<String, String> reglees) {
    final s = <String>{...reglees.keys};
    for (final f in c.magasin.collection('factures').actives) {
      for (final l in lignesDe(f)) {
        final k = _t(l['categorie'] ?? l['nature']).toLowerCase();
        if (k.isNotEmpty) s.add(k);
      }
    }
    return s.toList()..sort();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mag = c.magasin;
    final service = serviceParametres(mag, auteur: () => acteur(c).nom, horloge: () => c.aujourdhui);
    final peut = _peutRegler(c);
    return ListenableBuilder(
        listenable: Listenable.merge([mag.collection(parCollectionParametres), mag.collection(mecefCollectionReferentiel)]),
        builder: (context, _) {
          final jour = parametreDateIso(c.aujourdhui);
          final reglees = mecefLireGroupesTaxeParCategorie(service.valeur(mecefCleEmecefGroupesTaxeParCategorie, jour));
          final global = _t(service.valeur(mecefCleEmecefGroupeTaxe, jour));
          final ref = ReferentielEmcf.enVigueur(mag.collection(mecefCollectionReferentiel).actives, jour);
          final groupes = ref?.groupesTaxe ?? const <EntreeEmcf>[];
          if (_f == null) {
            _categories = _lireCategories(c, reglees);
            final options = [
              OptionChamp('', global.isEmpty ? 'Groupe global (non réglé)' : 'Groupe global ${libelleGroupe(global)}'),
              for (final g in groupes) OptionChamp(g.code, g.libelle.isEmpty ? libelleGroupe(g.code) : '${libelleGroupe(g.code)} ${g.libelle}'),
              for (final g in reglees.values.toSet())
                if (!groupes.any((x) => x.code == g)) OptionChamp(g, '${libelleGroupe(g)} — hors référentiel'),
            ];
            _f = ControleurFormulaire([
              for (final k in _categories)
                ChampDef(nom: 'cat:$k', libelle: libelleCategorieLigne(k) == k ? k : '${libelleCategorieLigne(k)} ($k)', type: TypeChamp.select, col: ColChamp.demi, options: options),
              const ChampDef(nom: 'nouvelle', libelle: 'Autre catégorie (identifiant)', col: ColChamp.demi, indicatif: 'identifiant de la catégorie de ligne'),
              ChampDef(nom: 'nouveauGroupe', libelle: 'Groupe de l’autre catégorie', type: TypeChamp.select, col: ColChamp.demi, options: options),
            ], {
              for (final k in _categories) 'cat:$k': reglees[k] ?? '',
              'nouvelle': '',
              'nouveauGroupe': '',
            });
          }
          return CarteSigh(
              key: const Key('mecef:onglet-groupes'),
              titre: 'Groupe de taxe par catégorie de prestation',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DescListeSigh([
                  ('Groupe global des lignes', global.isEmpty ? 'non réglé (onglet « API », compte e-MECeF)' : libelleGroupe(global)),
                  ('Groupes du référentiel e-MCF', groupes.isEmpty ? 'référentiel absent' : groupes.map((g) => libelleGroupe(g.code)).join(' · ')),
                  ('Catégories réglées', reglees.isEmpty ? 'aucune : toute ligne prend le groupe global' : reglees.entries.map((e) => '${e.key} → ${libelleGroupe(e.value)}').join(' ; ')),
                ]),
                const SizedBox(height: 8),
                const Wrap(spacing: 8, runSpacing: 4, children: [BadgeSigh('À valider', ton: TonSigh.attention)]),
                const SizedBox(height: 8),
                const NoteSigh('Le groupe est figé sur chaque ligne à l’émission : un changement ne vaut que pour les factures à venir, jamais pour une pièce déjà émise.', icone: LucideIcons.info),
                const SizedBox(height: 12),
                if (!peut)
                  _garde(c, 'La correspondance se règle')
                else ...[
                  FormulaireSigh(controleur: _f!),
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: BoutonSigh(
                          key: const Key('mecef:groupes-enregistrer'),
                          libelle: 'Enregistrer la correspondance',
                          icone: LucideIcons.save,
                          onPressed: () {
                            final v = _f!.valider();
                            if (v == null) return;
                            final neuve = <String, String>{
                              for (final k in _categories)
                                if (_t(v['cat:$k']).isNotEmpty) k: _t(v['cat:$k']).toUpperCase(),
                            };
                            final autre = _t(v['nouvelle']).toLowerCase();
                            if (autre.isNotEmpty) {
                              if (_t(v['nouveauGroupe']).isEmpty || autre.contains(RegExp('[=:;,]'))) {
                                return _refus(context, 'MECEF_GROUPE_CATEGORIE_INVALIDE', 'L’autre catégorie exige un identifiant sans « = », « : », « ; » ni « , » et un groupe de taxe.',
                                    'Choisir le groupe, ou vider l’identifiant.');
                              }
                              neuve[autre] = _t(v['nouveauGroupe']).toUpperCase();
                            }
                            final texte = (neuve.keys.toList()..sort()).map((k) => '$k=${neuve[k]}').join('; ');
                            final ancien = (reglees.keys.toList()..sort()).map((k) => '$k=${reglees[k]}').join('; ');
                            if (texte == ancien) {
                              ToastsSigh.afficher(context, 'Correspondance inchangée.', type: TypeToast.info);
                              return;
                            }
                            final r = service.regler(mecefCleEmecefGroupesTaxeParCategorie, texte, jour, motif: 'Réglé à « Configuration fiscale › Groupes de taxe ».');
                            if (!r.ok) return _refus(context, r.refus!.code, r.refus!.motif, r.refus!.geste);
                            setState(() {
                              _f?.dispose();
                              _f = null;
                            });
                            ToastsSigh.afficher(context, 'Correspondance des groupes de taxe enregistrée.', type: TypeToast.succes, detail: 'Elle vaut pour les factures émises à partir de maintenant.');
                          })),
                ],
              ]));
        });
  }
}

// --- Aperçu du ticket -----------------------------------------------------------------------------------------------------------------------

/// « Aperçu du ticket » : le ticket tel que l'identité et l'imprimante de caisse en vigueur l'impriment, sur des lignes fictives marquées « EXEMPLE ».
class OngletApercuTicket extends StatelessWidget {
  const OngletApercuTicket({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final imp = imprimanteCaisseDuPoste(c.magasin, c.aujourdhui);
    return CarteSigh(
        key: const Key('mecef:onglet-ticket'),
        titre: 'Aperçu du ticket de caisse',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([('Imprimante de caisse', imp.resume), ('Mention imprimée', mentionTicketExemple)]),
          const SizedBox(height: 8),
          const NoteSigh('Le ticket d’aperçu est fictif : il ne porte ni code MECeF/DGI, ni QR code, ni compteur, et n’appelle pas le dispositif fiscal.', icone: LucideIcons.info),
          const SizedBox(height: 12),
          Align(
              alignment: Alignment.centerLeft,
              child: BoutonSigh(
                  key: const Key('mecef:ticket-previsualiser'), libelle: 'Prévisualiser le ticket', icone: LucideIcons.receiptText, onPressed: () => previsualiserTicket(context))),
        ]));
  }
}

// --- Boîtier de ce poste --------------------------------------------------------------------------------------------------------------------

/// La carte d'état de « Boîtier de ce poste » : le poste, son NIM, ce que le dispositif a rendu (numéro de série, expiration du jeton, derniers compteurs), le voyant du DERNIER
/// test réel, le ticket de test non fiscal, et le changement de NIM réservé à l'administrateur.
class CarteBoitierPoste extends StatelessWidget {
  const CarteBoitierPoste({super.key});

  void _changerNim(BuildContext context, ContexteEcran c, String? ancien) {
    final f = ControleurFormulaire([
      const ChampDef(nom: 'nim', libelle: 'Nouveau NIM du boîtier de ce poste', requis: true, col: ColChamp.plein),
      const ChampDef(nom: 'motif', libelle: 'Motif du changement', requis: true, col: ColChamp.plein, indicatif: 'remplacement du boîtier, autre compte…'),
    ]);
    afficherModale<void>(context,
        titre: 'Changer le NIM',
        sousTitre: ancien == null ? 'Aucun NIM connu sur ce poste' : 'NIM actuel : $ancien',
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          FormulaireSigh(controleur: f),
          const SizedBox(height: 8),
          const NoteSigh('Le changement s’écrit au journal fiscal, qui ne se modifie pas. Les pièces déjà émises gardent le NIM sous lequel elles ont été certifiées.', icone: LucideIcons.info),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('mecef:nim-enregistrer'),
                  libelle: 'Enregistrer le NIM',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) return;
                    final neuf = _t(v['nim']);
                    if (neuf == (ancien ?? '')) return _refus(context, 'MECEF_NIM_INCHANGE', 'Le NIM saisi est déjà celui de ce poste.', 'Saisir le nouveau NIM, ou annuler.');
                    journaliserEvenementFiscal(c.magasin,
                        type: jfChangementNim, nim: neuf, resultat: 'NIM déclaré par l’administrateur', detail: 'Ancien NIM : ${ancien ?? 'aucun'} — motif : ${_t(v['motif'])}', maintenant: c.aujourdhui);
                    c.magasin.journaliser('Changement de NIM', 'MECEF', 'Boîtier', neuf, {'nim': ancien}, {'nim': neuf, 'motif': _t(v['motif'])});
                    fermer();
                    ToastsSigh.afficher(context, 'NIM de ce poste changé.', type: TypeToast.succes, detail: 'Écrit au journal fiscal.');
                  }),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mag = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([journalFiscal(mag), mag.collection('audit'), mag.collection('factures'), dernierStatutEmecef]),
        builder: (context, _) {
          final emecef = modeMecefDuPoste(mag, c.aujourdhui) == 'emecef';
          final test = emecef ? dernierTestEmecef() : dernierTestBoitier(mag);
          final nim = dernierNimConnu(mag);
          final statut = dernierStatutEmecef.value;
          final fv = derniersCompteurs(mag, 'factures'), fa = derniersCompteurs(mag, 'avoirs');
          final voyant = test.jamais ? TonSigh.neutre : (test.ok == true ? TonSigh.succes : TonSigh.danger);
          return CarteSigh(
              key: const Key('mecef:boitier-poste'),
              titre: 'État du boîtier de ce poste',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DescListeSigh([
                  ('Poste', _t(mag.poste).isEmpty ? '—' : _t(mag.poste)),
                  ('Mode de certification', mecefLibellesModes[modeMecefDuPoste(mag, c.aujourdhui)] ?? modeMecefDuPoste(mag, c.aujourdhui)),
                  ('NIM', nim ?? 'non rendu par le dispositif'),
                  ('Numéro de série', 'non rendu par l’appareil'),
                  ('Expiration du jeton', _t(statut?.jetonValideJusqu).isEmpty ? 'inconnue (tester la configuration pour la lire)' : _t(statut?.jetonValideJusqu)),
                  ('Derniers compteurs des ventes (FV)', fv.isEmpty ? 'non rendus' : fv),
                  ('Derniers compteurs des avoirs (FA)', fa.isEmpty ? 'non rendus' : fa),
                  ('Voyant', BadgeSigh(key: const Key('mecef:boitier-voyant'), test.libelleIssue, ton: voyant)),
                  ('Dernier test', test.jamais ? 'Jamais testé' : '${test.libelleDate}${test.detail.isEmpty ? '' : ' — ${test.detail}'}'),
                ]),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (c.droit.editer)
                    BoutonSigh(
                        key: const Key('mecef:ticket-test'),
                        libelle: 'Imprimer un ticket de test',
                        icone: LucideIcons.receiptText,
                        variante: VarianteBouton.secondaire,
                        onPressed: () => imprimerTicketTest(context)),
                  // Geste réservé : sans lui, la commande est ABSENTE.
                  if (c.droit.editer && gestePeutEcran(c, gesteSystemeAdministrer))
                    BoutonSigh(
                        key: const Key('mecef:nim-changer'), libelle: 'Changer le NIM', icone: LucideIcons.squarePen, variante: VarianteBouton.secondaire, onPressed: () => _changerNim(context, c, nim)),
                ]),
                const SizedBox(height: 8),
                const NoteSigh('Le ticket de test est NON FISCAL : il porte « $mentionTicketTest », n’appelle pas le dispositif et n’avance aucun compteur.', icone: LucideIcons.info),
              ]));
        });
  }
}
