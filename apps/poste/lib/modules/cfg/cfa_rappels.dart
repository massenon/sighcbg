import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_installation.dart';
import '../../core/service_parametres.dart';
import '../../kit/kit.dart';
import '../../kit/validation_poste.dart';
import '../../shell/contexte_ecran.dart';
import 'cfa_commun.dart';
import 'cfg_parametres.dart' show PanneauParametres;

/// `cfg-rappels` — « Rappels & messages » : DEUX objets distincts. Le MODÈLE de message est un gabarit administrable, avec ses variables, écrit une fois ;
/// le RAPPEL est son envoi à une occasion donnée. Les confondre obligerait à ressaisir le texte à chaque anniversaire. LE LOGICIEL PRÉPARE, IL N'ENVOIE PAS :
/// il fonctionne hors ligne, sans passerelle SMS ni serveur de messagerie — prétendre l'envoyer serait mentir sur ce qui se passe.
class EcranRappels extends StatefulWidget with EcranMaquette {
  const EcranRappels({super.key});
  @override
  String get titre => 'Rappels & messages';
  @override
  String get description => 'Modèles de message administrables et rappels à échéance : anniversaires, nouvel an, fêtes, rendez-vous.';
  @override
  String get regle =>
      'Le modèle s’écrit une fois, le rappel est son envoi. Les confondre obligerait à ressaisir le texte à chaque occasion. Le logiciel prépare le message et le met en file : il ne l’envoie pas — le prototype fonctionne hors ligne, sans passerelle.';

  @override
  State<EcranRappels> createState() => _EcranRappelsState();
}

class _EcranRappelsState extends State<EcranRappels> {
  bool _amorce = false;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final modeles = c.magasin.collection('modelesMessage');
    final rappels = c.magasin.collection('rappels');
    // L'amorçage vient AVANT le premier rendu (un piège déjà payé trois fois) : les six modèles proposés, VALIDÉS (Direction, 02/12/2026).
    if (!_amorce) {
      _amorce = true;
      if (modeles.toutes.isEmpty) {
        for (final m in cfaModelesProposes) {
          modeles.inserer({'statut': 'actif', 'occasion': m.$1, 'libelle': m.$2, 'texte': m.$3, 'actif': true, ...cfaTracesModeleValide(c.aujourdhui), 'source': cfaSourceModeleValide}, prefixe: 'MSG');
        }
      }
      // E5200 : les modèles de la maquette ne sont pas tous proposables au SMS (« Résultat disponible », « Rappel de règlement », deux vœux qui disent « santé »). Les modèles NEUTRES
      // du canal SMS (jour, heure, clinique) naissent à côté, une seule fois : les envois automatiques et la composition à la passerelle les utilisent.
      if (!modeles.toutes.any((m) => m['canal'] == 'sms')) {
        for (final m in smsModelesProposes) {
          modeles.inserer(
              {'statut': 'actif', 'occasion': m.$1, 'libelle': m.$2, 'texte': m.$3, 'actif': true, 'canal': 'sms', ...cfaTracesModeleValide(c.aujourdhui), 'source': cfaSourceModeleSmsValide},
              prefixe: 'MSG');
        }
      }
    }
    return ListenableBuilder(
        listenable: Listenable.merge([modeles, rappels]),
        builder: (ctx, _) {
          final ms = modeles.actives;
          final rs = rappels.actives;
          final enFile = rs.where((r) => r['etat'] == 'en_file').length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cfaLectureSeule(c),
            cfaKpis([
              CfaKpi('Modèles de message', nombre(ms.length), 'message-square', 'navy'),
              CfaKpi('Modèles actifs', nombre(ms.where((m) => cfaVrai(m['actif'])).length), 'check-check', 'success'),
              CfaKpi('Rappels préparés', nombre(rs.length), 'bell-ring', 'info'),
              CfaKpi('En file d’envoi', nombre(enFile), 'send', enFile > 0 ? 'warning' : 'neutral', 'le logiciel prépare, il n’envoie pas'),
            ]),
            const SizedBox(height: 16),
            const NoteSigh(
                'Le prototype compose les messages et les met en file. Il ne les envoie pas : la solution fonctionne hors ligne, sans passerelle SMS ni serveur de messagerie. Prétendre l’envoi serait mentir sur ce qui se passe — et la clinique croirait ses patients prévenus.',
                ton: TonSigh.attention,
                icone: LucideIcons.wifiOff),
            const SizedBox(height: 12),
            NoteSigh(
                'L’envoi réel passe par la poste mère : l’écran « Passerelle SMS » dépose le message composé au relais, qui l’envoie par le fournisseur réglé dans son fichier de réglages '
                '(${[for (final f in smsFournisseurs) f.libelle].join(', ')}) et lui indique les variables qu’il attend. Un poste sans mère ni relais ne l’envoie pas.',
                key: const Key('rappels:passerelle-sms'),
                icone: LucideIcons.radioTower),
            const SizedBox(height: 16),
            OngletsSigh(onglets: [
              OngletDef(id: 'modeles', libelle: 'Modèles de message', compte: ms.length, construire: (_) => const _OngletModeles()),
              OngletDef(id: 'rappels', libelle: 'Rappels préparés', compte: rs.length, construire: (_) => const _OngletRappels()),
              OngletDef(id: 'variables', libelle: 'Variables', compte: cfaVariablesMessage.length, construire: (_) => const _OngletVariables()),
              // LES DÉCLENCHEURS (Configuration v2, 07/12/2026) : rendez-vous J-n, patiente perdue de vue en CPN, relance assurance niveaux 1 à 3 ; canal et branchement.
              OngletDef(id: 'declencheurs', libelle: 'Déclencheurs', compte: declencheursRappel.length, construire: (_) => const _OngletDeclencheurs()),
            ]),
          ]);
        });
  }
}

String _apercu(ContexteEcran c, Object? texte) =>
    cfaApercuMessage('${texte ?? ''}', clinique: IdentiteClinique.nom, telephone: CfaIdentite.telephoneRdv, jour: iso(c.aujourdhui));

class _OngletModeles extends StatelessWidget {
  const _OngletModeles();

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return CfaTableau(
      collection: 'modelesMessage',
      validation: const ValidationCrud('modeles_messages'),
      entite: 'Modèle',
      libelleNouveau: 'Nouveau modèle',
      titreCreation: 'Modèle de message',
      prefixeId: 'MSG',
      messageVide: 'Aucun modèle de message.',
      nomExport: 'modeles-message',
      colonnes: [
        const ColonneTableau(cle: 'libelle', libelle: 'Modèle'),
        ColonneTableau(cle: 'occasion', libelle: 'Occasion', texte: (r) => cfaLibelleOccasion(r['occasion'])),
        ColonneTableau(
            cle: 'texte',
            libelle: 'Texte',
            texte: (r) => cfaCoupeTexte('${r['texte'] ?? ''}'),
            rendu: (_, r) => Text(cfaCoupeTexte('${r['texte'] ?? ''}'), style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500))),
        ColonneTableau(
            cle: 'actif',
            libelle: 'Actif',
            texte: (r) => cfaVrai(r['actif']) ? 'Oui' : 'Non',
            rendu: (_, r) => cfaVrai(r['actif']) ? const BadgeSigh('Oui', ton: TonSigh.succes) : const BadgeSigh('Non')),
        ColonneTableau(
            cle: 'sms',
            libelle: 'Par SMS',
            sansCoupure: true,
            texte: (r) => smsMotifModeleNonProposable(occasion: r['occasion'], texte: '${r['texte'] ?? ''}') == null ? 'Proposé' : 'Non proposé',
            rendu: (_, r) {
              final motif = smsMotifModeleNonProposable(occasion: r['occasion'], texte: '${r['texte'] ?? ''}');
              return motif == null ? const BadgeSigh('Proposé', ton: TonSigh.succes) : Tooltip(message: motif, child: const BadgeSigh('Non proposé', ton: TonSigh.attention));
            }),
        ColonneTableau(
            cle: 'aValider',
            libelle: 'Validation',
            texte: (r) => cfaVrai(r['aValider']) || cfaVrai(r['valideLe']) ? ValidationPoste(c).texteBadge('modeles_messages', r['id']) : 'sans objet',
            rendu: (_, r) => cfaVrai(r['aValider']) || cfaVrai(r['valideLe'])
                ? (ValidationPoste(c).badge('modeles_messages', r['id']) ?? const BadgeSigh('À valider', ton: TonSigh.attention))
                : Text('sans objet', style: TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate300))),
      ],
      champs: (e) => [
        ChampDef(nom: 'occasion', libelle: 'Occasion', type: TypeChamp.select, requis: true, options: [for (final o in cfaOccasions) OptionChamp(o.$1, o.$2)]),
        const ChampDef(nom: 'libelle', libelle: 'Intitulé du modèle', requis: true),
        ChampDef(
            nom: 'texte',
            libelle: 'Texte du message',
            type: TypeChamp.textarea,
            lignes: 5,
            requis: true,
            aide: 'Variables reconnues : ${cfaVariablesMessage.map((x) => x.$1).join(' · ')}'),
        const ChampDef(nom: 'actif', libelle: 'Modèle actif', type: TypeChamp.case_),
      ],
      fiche: (s, e) => e == null ? {'source': 'Rédigé par l’administrateur', ...s} : {...s},
      detail: (ctx, r) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DescListeSigh([
          ('Intitulé', '${r['libelle'] ?? ''}'),
          ('Occasion', cfaLibelleOccasion(r['occasion'])),
          ('Actif', cfaVrai(r['actif']) ? 'Oui' : 'Non'),
          ('Origine', cfaOuTiret(r['source'])),
          ('Canal SMS', smsMotifModeleNonProposable(occasion: r['occasion'], texte: '${r['texte'] ?? ''}') ?? 'Proposé : le jour, l’heure et la clinique, aucune donnée de santé.'),
        ]),
        const SizedBox(height: 16),
        cfaSection('Texte du modèle', Text('${r['texte'] ?? ''}', style: const TextStyle(fontSize: 14, height: 20 / 14, color: JetonsShell.slate600))),
        const SizedBox(height: 16),
        cfaSection(
            'Aperçu, variables remplacées',
            Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: JetonsShell.slate50, borderRadius: BorderRadius.circular(8)),
                child: Text(_apercu(c, r['texte']), style: const TextStyle(fontSize: 14, height: 20 / 14, color: JetonsShell.slate700)))),
      ]),
      titreDetail: (r) => '${r['libelle']}',
    );
  }
}

class _OngletRappels extends StatelessWidget {
  const _OngletRappels();

  void _preparer(BuildContext ctx, ContexteEcran c) {
    final col = c.magasin.collection('rappels');
    var rang = rangMaximal('cfg.rappels', date: c.aujourdhui, existants: col.toutes) + 1;
    final r = cfaPreparerAnniversaires(
        modeles: c.magasin.collection('modelesMessage').actives,
        patients: c.magasin.collection('patients').actives,
        rappelsExistants: col.toutes,
        jour: iso(c.aujourdhui),
        clinique: IdentiteClinique.nom,
        telephone: CfaIdentite.telephoneRdv,
        prochaineRef: () => numeroFormate('cfg.rappels', date: c.aujourdhui, rang: rang++));
    if (r.erreur != null) {
      ToastsSigh.afficher(ctx, r.erreur!, type: TypeToast.erreur);
      return;
    }
    if (r.concernes == 0) {
      ToastsSigh.afficher(ctx, r.message, type: TypeToast.info);
      return;
    }
    for (final f in r.rappels) {
      col.inserer({'statut': 'actif', ...f, '_creePar': acteur(c).nom, '_creeLe': c.aujourdhui.toIso8601String()}, prefixe: 'RPL');
    }
    ToastsSigh.afficher(ctx, r.message,
        type: r.faits > 0 ? TypeToast.succes : TypeToast.info, detail: 'Les messages sont EN FILE : le logiciel ne les envoie pas.');
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('rappels');
    return ListenableBuilder(
        listenable: col,
        builder: (ctx, _) => TableauSigh(
              // Plus récent d'abord (`sortBy(dateEcheance).reverse()`).
              lignes: trierPar(col.actives, (r) => r['dateEcheance']).reversed.toList(),
              messageVide: 'Aucun rappel préparé.',
              nomExport: 'rappels',
              archivage: ArchivageLot(collection: col, droit: c.droit.annuler, entite: 'rappel'),
              actions: [
                if (c.droit.editer)
                  BoutonSigh(libelle: 'Préparer les anniversaires du jour', icone: LucideIcons.cake, taille: TailleBouton.sm, onPressed: () => _preparer(context, c)),
              ],
              colonnes: [
                const ColonneTableau(cle: 'reference', libelle: 'Référence'),
                const ColonneTableau(cle: 'occasion', libelle: 'Occasion'),
                const ColonneTableau(cle: 'destinataire', libelle: 'Destinataire'),
                const ColonneTableau(cle: 'telephone', libelle: 'Téléphone'),
                ColonneTableau(cle: 'dateEcheance', libelle: 'Échéance', texte: (r) => dateFR(DateTime.parse('${r['dateEcheance']}'))),
                ColonneTableau(
                    cle: 'etat',
                    libelle: 'État',
                    texte: (r) => r['etat'] == 'en_file' ? 'En file' : '${r['etat'] ?? ''}',
                    rendu: (_, r) => r['etat'] == 'en_file' ? const BadgeSigh('En file', ton: TonSigh.attention) : BadgeSigh('${r['etat'] ?? ''}')),
              ],
              // Un rappel se consulte et s'archive ; il ne se MODIFIE pas : le message est composé (écart E848 — la maquette y offre un « Modifier » qui échoue).
              actionsLigne: (ctx2, r) => [
                BoutonIcone(
                    icone: LucideIcons.eye,
                    libelle: 'Consulter',
                    onPressed: () => afficherTiroir<void>(ctx2,
                        titre: '${r['reference']}',
                        largeurMax: 672,
                        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          DescListeSigh([
                            ('Référence', '${r['reference'] ?? ''}'),
                            ('Occasion', '${r['occasion'] ?? ''}'),
                            ('Destinataire', '${r['destinataire'] ?? ''}'),
                            ('Téléphone', cfaOuTiret(r['telephone'])),
                            ('Échéance', dateFR(DateTime.parse('${r['dateEcheance']}'))),
                            ('État', '${r['etat'] ?? ''}'),
                          ]),
                          const SizedBox(height: 16),
                          cfaSection(
                              'Message composé',
                              Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(color: JetonsShell.slate50, borderRadius: BorderRadius.circular(8)),
                                  child: Text('${r['message'] ?? ''}', style: const TextStyle(fontSize: 14, height: 20 / 14, color: JetonsShell.slate700)))),
                        ]))),
                if (c.droit.annuler) BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver', onPressed: () => cfaArchiver(ctx2, col, r)),
              ],
            ));
  }
}

class _OngletVariables extends StatelessWidget {
  const _OngletVariables();

  @override
  Widget build(BuildContext context) => cfaPile([
        const NoteSigh(
            'Ces jetons sont remplacés au moment de composer le message. Un jeton inconnu reste tel quel dans le texte — visible, donc corrigeable, plutôt que remplacé par du vide.',
            icone: LucideIcons.braces),
        MiniTableauSigh(colonnes: [
          ColonneMini('Jeton', (l) => '${l['jeton']}'),
          ColonneMini('Remplacé par', (l) => '${l['description']}'),
        ], lignes: [
          for (final v in cfaVariablesMessage) {'jeton': v.$1, 'description': v.$2}
        ]),
      ], espace: 12);
}


/// L'onglet « Déclencheurs » : QUAND un rappel se prépare et PAR QUEL CANAL. Les délais et les canaux sont des paramètres DATÉS (réglés ici, sur la mère, par le panneau commun) ;
/// chaque déclencheur dit qui valide sa valeur et ce qui n'est pas encore branché pour l'envoi réel (le logiciel prépare ; il ne prétend jamais avoir envoyé).
class _OngletDeclencheurs extends StatelessWidget {
  const _OngletDeclencheurs();

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final service = serviceParametres(c.magasin, auteur: () => 'lecture');
    final jour = parametreDateIso(c.aujourdhui);
    final rattache = ServiceInstallation.de(c.magasin).rattache;
    return ListenableBuilder(
        listenable: Listenable.merge([c.magasin.collection(parCollectionParametres), c.magasin.collection('rendezvous')]),
        builder: (ctx, _) {
          String valeur(String cle) => '${service.valeur(cle, jour) ?? ''}'.trim();
          final joursAvant = rappelJoursAvantRdv(service.valeur(cleRappelRdvJoursAvant, jour));
          final rdvDus = rappelsRdvADeclencher(c.magasin.collection('rendezvous').actives, jour, joursAvant);
          final delaisRelance = relanceDelaisNiveaux([for (final k in clesRelanceAssuranceNiveaux) service.valeur(k, jour)]);
          String delaiTexte(DeclencheurRappel d) => switch (d.code) {
                'rdv' => '$joursAvant jour(s) avant le rendez-vous (${rdvDus.length} rendez-vous à rappeler aujourd’hui)',
                'cpn' => valeur(d.clesDelai.single).isEmpty ? 'Non fixé' : '${valeur(d.clesDelai.single)} jours sans visite',
                _ => [
                    for (var i = 0; i < delaisRelance.length; i++) 'niveau ${i + 1} : ${delaisRelance[i] == null ? 'non fixé' : '${delaisRelance[i]} j'}'
                  ].join(' · '),
              };
          return cfaPile([
            const NoteSigh(
                'Un déclencheur PRÉPARE le rappel à partir du modèle de son occasion. Le canal interne est toujours disponible ; l’écran dit, pour le SMS et le courriel, ce qui n’est pas encore branché.',
                icone: LucideIcons.bellRing),
            for (final d in declencheursRappel)
              () {
                final canal = valeur(d.cleCanal).isEmpty ? canalInterne : valeur(d.cleCanal);
                final branche = CanalRappel.brancheFor(d.code, canal);
                return CarteSigh(
                    key: Key('rappels:declencheur:${d.code}'),
                    titre: d.libelle,
                    child: cfaPile([
                      cfaDiscret(d.description),
                      DescListeSigh([
                        ('Délai', delaiTexte(d)),
                        ('Canal', libellesCanauxRappel[canal] ?? canal),
                        ('Valeur à valider par', d.quiValide),
                      ]),
                      if (branche != null) NoteSigh(branche, key: Key('rappels:non-branche:${d.code}'), ton: TonSigh.attention, icone: LucideIcons.plugZap),
                    ], espace: 8));
              }(),
            cfaSection(
                'Régler les délais et les canaux',
                PanneauParametres(
                    c: c,
                    estMere: !rattache,
                    seulementCles: {for (final d in declencheursRappel) ...d.clesDelai, for (final d in declencheursRappel) d.cleCanal})),
          ], espace: 12);
        });
  }
}
