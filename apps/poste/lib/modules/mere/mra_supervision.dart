import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../mere/client_mere.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'affichage_code.dart';
import 'mra_affectation.dart';
import 'mra_commun.dart';
import 'mra_source.dart' show SourceMra;

/// Les trois écrans « santé et appareils » de la console mère : supervision (M-01), appareils et appairage (M-02), conflits et doublons (M-03).
/// Ils ajoutent à la console existante (`lib/mere/console.dart`) la mise en page de la coque, les en-têtes de la fiche de parité et la
/// distinction entre « rien à signaler » et « la mère ne le dit pas ».

Widget sectionMra(String titre, Widget corps) =>
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(titre,
              style: const TextStyle(
                  color: JetonsShell.slate900,
                  fontSize: 16,
                  height: 24 / 16,
                  fontWeight: FontWeight.w600))),
      corps,
    ]);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// mere-supervision
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranMraSupervision extends EcranMra {
  const EcranMraSupervision({super.key, super.source, super.intervalle, super.maintenant});
  @override
  String get titre => 'Supervision';
  @override
  String get description =>
      'Santé de la mère d’un coup d’œil : base, disque, sauvegarde, relais, postes, horloges, intégrité.';
  @override
  List<(String, String)> get voisins => const [
        ('mere-appareils', 'Appareils et appairage'),
        ('mere-conflits', 'Conflits et doublons'),
      ];
  @override
  State<EcranMraSupervision> createState() => _EtatSupervision();
}

class _EtatSupervision extends EtatEcranMra<EcranMraSupervision> {
  LectureMra<EtatMere> _etat = const LectureMra(null);
  LectureMra<Supervision> _sante = const LectureMra(null);

  @override
  Future<void> charger() async {
    _etat = await lire((s) => s.etat());
    _sante = await lire((s) => s.supervision());
  }

  String _libelleAlerte(Map<String, Object?> a) => switch (a['type']) {
        'authentification' => 'Enveloppe altérée : authentification échouée (rang ${a['n']})',
        'trou' => 'Enveloppe manquante : attendu le rang ${a['attendu']}, reçu ${a['recu']}',
        'appareil_inconnu' => 'Appareil inconnu ou code invalide',
        'revocation_relais_differee' => 'Révocation à répercuter au relais',
        final t => '$t',
      };

  @override
  Widget build(BuildContext context) {
    final e = _etat.valeur;
    final s = _sante.valeur;
    final (tonSante, libSante) = switch (s?.etat) {
      'ok' => (TonSigh.succes, 'OK'),
      'attention' => (TonSigh.attention, 'À surveiller'),
      'alerte' => (TonSigh.danger, 'ALERTE'),
      null => (TonSigh.neutre, null),
      _ => (TonSigh.neutre, 'Inconnu'),
    };
    final retard = e?.retardRelais;
    final noms = [for (final a in e?.appareils ?? const <Appareil>[]) (uuid: a.uuid, etiquette: a.etiquette)];
    return corps([
      grilleKpi([
        KpiSigh(libelle: 'Santé de la mère', valeur: libSante ?? nonDisponible, ton: tonSante, icone: LucideIcons.heartPulse,
            indice: s == null ? 'le service de la mère ne répond pas' : null),
        kpiMra('Époque', e?.epoch, icone: LucideIcons.history),
        kpiMra('Opérations', e?.seqMax, icone: LucideIcons.listOrdered),
        kpiMra('Retard vers le relais', retard,
            indice: retard == null ? null : 'opérations pas encore répliquées (chiffrées)',
            ton: retard == null || retard == 0 ? TonSigh.succes : TonSigh.attention,
            icone: LucideIcons.cloudUpload),
      ]),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (peutEcrire)
          BoutonSigh(
              libelle: 'Sauvegarder maintenant',
              icone: LucideIcons.save,
              onPressed: () => geste((x) => x.sauvegarderMaintenant(), ok: 'Sauvegarde chiffrée effectuée.')),
        BoutonSigh(libelle: 'Actualiser', icone: LucideIcons.refreshCw, variante: VarianteBouton.secondaire, onPressed: actualiser),
      ]),
      CarteSigh(
          titre: 'Contrôles',
          sansRemplissage: true,
          child: tableauMra(
            colonnes: [
              const ColonneTableau(cle: 'nom', libelle: 'Contrôle'),
              ColonneTableau(cle: 'etatTexte', libelle: 'État', triable: false, rendu: (_, l) => badgeEtat('${l['etat']}'), texte: (l) => '${l['etatTexte']}'),
              const ColonneTableau(cle: 'detail', libelle: 'Détail', triable: false),
            ],
            lignes: [
              for (final c in s?.controles ?? const <Controle>[])
                {'id': c.nom, 'nom': c.nom, 'etat': c.etat, 'etatTexte': badgeTexte(c.etat), 'detail': c.detail}
            ],
            messageVide: s == null ? 'Contrôles $nonDisponible.' : 'Aucun contrôle renvoyé par la mère.',
            indiceVide: s == null ? 'Le service de la mère ne répond pas : un état inconnu ne rassure jamais.' : null,
            nomExport: 'controles-mere',
          )),
      if (e != null) ..._volets(e, noms),
    ]);
  }

  String badgeTexte(String etat) => switch (etat) { 'ok' => 'OK', 'attention' => 'À surveiller', 'alerte' => 'ALERTE', _ => 'Inconnu' };

  List<Widget> _volets(EtatMere e, List<({String uuid, String etiquette})> noms) => [
        if (e.derives.isNotEmpty)
          NoteSigh('Horloge à vérifier (dérive supérieure à 2 min) : ${e.derives.map((u) => nomAppareil(u, noms)).join(', ')}.', ton: TonSigh.attention),
        if (e.restauration != null) NoteSigh('Restauration : ${e.restauration}', ton: TonSigh.attention),
        sectionMra(
            'Intégrité et alertes',
            e.alertes.isEmpty
                ? const VideSigh('Aucune alerte.', indice: 'Enveloppes altérées ou manquantes, appareils inconnus : rien à signaler.')
                : CarteSigh(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final a in e.alertes.reversed.take(50))
                      Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(children: [
                            const Icon(LucideIcons.triangleAlert, size: 16, color: JetonsShell.warning600),
                            const SizedBox(width: 8),
                            Expanded(child: Text('${_libelleAlerte(a)}${a['appareil'] == null ? '' : ' (${nomAppareil('${a['appareil']}', noms)})'}')),
                          ])),
                  ]))),
        if (e.bloques.isNotEmpty)
          sectionMra(
              'Appareils bloqués',
              CarteSigh(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final u in e.bloques)
                  Row(children: [
                    Expanded(child: Text(nomAppareil(u, noms))),
                    if (peutEcrire)
                      BoutonSigh(
                          libelle: 'Débloquer',
                          taille: TailleBouton.sm,
                          variante: VarianteBouton.secondaire,
                          onPressed: () => geste((x) => x.debloquer(u), ok: 'Appareil débloqué.')),
                  ]),
              ]))),
      ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// mere-appareils
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les colonnes SECONDAIRES du tableau « Appareils et appairage » (Direction, 25/11/2026, image 171) : masquées à l'ouverture, remises par le menu « Colonnes ». Le
/// motif d'un code annulé ou d'une révocation reste lisible sous l'état (refus nommé), même colonne « Motif » masquée.
const List<String> mraAppareilsColonnesSecondaires = ['emis', 'appaire', 'premiere', 'mdp', 'detail', 'chemin', 'horloge', 'version'];

class EcranMraAppareils extends EcranMra {
  const EcranMraAppareils({super.key, super.source, super.intervalle, super.maintenant});
  @override
  String get titre => 'Appareils et appairage';
  @override
  String get description =>
      'Postes fileuls et mobiles de la clinique : contact, retard, horloge, version ; appairer, révoquer, débloquer.';
  @override
  List<(String, String)> get voisins => const [
        ('mere-supervision', 'Supervision'),
        ('mere-conflits', 'Conflits et doublons'),
      ];
  @override
  State<EcranMraAppareils> createState() => _EtatAppareils();
}

class _EtatAppareils extends EtatEcranMra<EcranMraAppareils> {
  LectureMra<EtatMere> _etat = const LectureMra(null);

  /// Le choix du menu « Colonnes », gardé par l'écran : il survit à l'actualisation et à la reconstruction du tableau.
  List<String> _colonnesMasquees = mraAppareilsColonnesSecondaires;

  @override
  Future<void> charger() async => _etat = await lire((s) => s.etat());

  static String _type(String role) => appLibelleType(role);

  /// Le geste réservé « gérer l'appairage » (24/11/2026) : sans lui, Appairer, Modifier, Régénérer, Annuler et Révoquer sont ABSENTS ; le tableau se lit avec le seul droit de l'écran.
  bool get _peutGerer => peutEcrire && gestePeutEcran(ContexteEcran.of(context), gesteGererAppairage);

  String get _par {
    final c = ContexteEcran.of(context);
    return c.utilisateur.isNotEmpty ? c.utilisateur : c.role;
  }

  /// Les utilisateurs système proposés : comptes actifs, rôle connu et non archivé, sans appairage actif ni code en attente (règle du domaine).
  List<UtilisateurAppairable> _utilisateurs() {
    final c = ContexteEcran.of(context);
    final m = c.donnees?.matrice;
    final e = _etat.valeur;
    final pris = <String>{
      for (final a in e?.appareils ?? const <Appareil>[])
        if (!a.revoque && (a.utilisateur ?? '').isNotEmpty) a.utilisateur!,
      for (final k in e?.codes ?? const <CodeEnAttente>[])
        if ((k.utilisateur ?? '').isNotEmpty) k.utilisateur!,
    };
    return appUtilisateursAppairables(c.magasin.collection('utilisateurs').toutes,
        dejaAttribues: pris, libelleRole: (r) => m == null ? r : m.libelle(r), roleArchive: m?.estArchive);
  }

  UtilisateurAppairable? _attribue(String? id, String? libelle, [String? role]) =>
      id == null || id.isEmpty ? null : (id: id, libelle: libelle ?? id, role: role ?? '');

  Future<void> _revoquer(Appareil a) async {
    final motif = await demanderMotifAppairage(context,
        titre: 'Révoquer cet appareil ?',
        message:
            '« ${a.etiquette.isEmpty ? a.uuid : a.etiquette} » sera coupé à son prochain échange. Ses données locales sont conservées (poste) ou effacées à son prochain contact (mobile) ; la ligne reste au registre (aucune suppression).',
        libelleOk: 'Révoquer');
    if (motif == null || !mounted) return;
    await _geste('/admin/appareil/revoquer', {'uuid': a.uuid, 'motif': motif, 'par': _par}, ok: 'Appareil révoqué.');
  }

  /// Retirer de la liste un code CLOS (annulé) : motif obligatoire ; la ligne quitte le tableau, elle reste au registre et au journal d'appairage.
  Future<void> _retirer(CodeEnAttente c) async {
    final motif = await demanderMotifAppairage(context,
        titre: 'Retirer ce code de la liste ?',
        message: 'Le code de « ${c.etiquette} » n’est plus valable. Il quitte le tableau ; il reste au registre et au journal d’appairage.',
        libelleOk: 'Retirer de la liste');
    if (motif == null || !mounted) return;
    await _geste('/admin/code/retirer', {'ref': c.ref, 'motif': motif, 'par': _par}, ok: 'Code retiré de la liste.');
  }

  Future<void> _annuler(CodeEnAttente c) async {
    final motif = await demanderMotifAppairage(context,
        titre: 'Annuler ce code ?', message: 'Le code de « ${c.etiquette} » ne servira plus. La ligne reste au registre (code annulé).', libelleOk: 'Annuler le code');
    if (motif == null || !mounted) return;
    await _geste('/admin/code/annuler', {'ref': c.ref, 'motif': motif, 'par': _par}, ok: 'Code annulé.');
  }

  Future<void> _modifierCode(CodeEnAttente c) async {
    final matrice = ContexteEcran.of(context).donnees?.matrice;
    final m = await demanderModificationAppairage(context,
        titre: 'Modifier le code en attente',
        etiquette: c.etiquette,
        poste: c.role != 'mobile',
        actuel: _attribue(c.utilisateur, c.utilisateurLibelle, c.profil),
        profilActuel: c.profil,
        matrice: matrice,
        utilisateurs: _utilisateurs());
    if (m == null || !mounted) return;
    await _geste(
        '/admin/code/modifier',
        {
          'ref': c.ref,
          'etiquette': m.etiquette,
          ...corpsAttribution(utilisateur: m.utilisateur, effacer: m.partage, par: _par),
          if (c.role != 'mobile') 'profil': m.profil ?? '',
        },
        ok: 'Code modifié.');
  }

  Future<void> _modifierAppareil(Appareil a) async {
    final matrice = ContexteEcran.of(context).donnees?.matrice;
    final m = await demanderModificationAppairage(context,
        titre: 'Modifier l’appareil',
        etiquette: a.etiquette,
        poste: a.role == 'fileul',
        actuel: _attribue(a.utilisateur, a.utilisateurLibelle, a.profil),
        profilActuel: a.profil,
        matrice: matrice,
        utilisateurs: _utilisateurs());
    if (m == null || !mounted) return;
    final s = source;
    if (s == null) return;
    final aff = AffichageCodeStable.capturer(context);
    try {
      final r = await s.appairage('POST', '/admin/appareil/modifier', {
        'uuid': a.uuid,
        'etiquette': m.etiquette,
        ...corpsAttribution(utilisateur: m.utilisateur, effacer: m.partage, par: _par),
        // Un profil de poste change seulement s'il est donné : pour un utilisateur attribué, son rôle ; sinon le profil choisi du poste partagé.
        if (a.role == 'fileul' && (m.utilisateur == null || m.utilisateur!.role.isNotEmpty)) 'profil': m.profil ?? '',
      });
      // RÉATTRIBUTION D'UN POSTE FILEUL (Direction, 24/11/2026) : la mère a émis un code de première connexion à usage unique pour le nouvel utilisateur ; il ne s'affiche qu'ici, une fois.
      final code = r['code'];
      if (code is String && code.isNotEmpty) {
        if (mounted) ToastsSigh.afficher(context, 'Poste réattribué : l’ancien utilisateur n’y est plus reconnu à son prochain échange.', type: TypeToast.succes);
        await _afficherCode(aff,
            etiquette: m.etiquette,
            code: code,
            profilPoste: m.profil ?? a.profil,
            utilisateur: m.utilisateur?.libelle);
      } else if (mounted) {
        ToastsSigh.afficher(context, 'Appareil modifié : la nouvelle version lui parvient à son prochain échange.', type: TypeToast.succes);
      }
    } catch (e) {
      if (mounted) ToastsSigh.afficher(context, phraseRefusAppairage(e), type: TypeToast.erreur);
    }
    await actualiser();
  }

  Future<void> _geste(String chemin, Map<String, Object?> corps, {required String ok}) async {
    final s = source;
    if (s == null) return;
    try {
      await s.appairage('POST', chemin, corps);
      if (mounted) ToastsSigh.afficher(context, ok, type: TypeToast.succes);
    } catch (e) {
      if (mounted) ToastsSigh.afficher(context, phraseRefusAppairage(e), type: TypeToast.erreur);
    }
    await actualiser();
  }

  Future<void> _renvoyer() async {
    final ok = await confirmerSigh(context,
        titre: 'Renvoyer vers tous les postes ?',
        message: 'Chaque poste fera un tirage complet de son périmètre et l’acquittera ; un poste éteint acquittera à sa reconnexion.',
        libelleOk: 'Renvoyer');
    if (ok) await geste((s) => s.renvoyerATous(), ok: 'Demande de renvoi déposée.');
  }

  /// RÉGÉNÉRER un code (en attente ou annulé) : l'ancien est annulé s'il servait encore, un nouveau code est émis avec la MÊME attribution.
  Future<void> _regenerer(CodeEnAttente c) async {
    final s = source;
    if (s == null) return;
    final aff = AffichageCodeStable.capturer(context);
    final par = _par;
    try {
      if (!c.annule) {
        await s.appairage('POST', '/admin/code/annuler', {'ref': c.ref, 'motif': 'Code régénéré', 'par': par});
      }
      final att = corpsAttribution(utilisateur: _attribue(c.utilisateur, c.utilisateurLibelle, c.profil), par: par);
      Future<void> emettre() async {
        if (c.role == 'mobile') {
          final r = await s.codeMobileEmis(c.etiquette, profil: c.profil ?? 'soignant', fonction: c.fonction, service: c.service, attribution: att);
          await _afficherCode(aff, etiquette: c.etiquette, code: r.code, cle: r.cle, profil: c.profil ?? '', fonction: c.fonction, utilisateur: c.utilisateurLibelle,
              reemettre: () => _reemettre(s, aff, r.ref, par, emettre, mobile: true));
        } else {
          final r = await s.codeAppareilEmis(c.etiquette, profil: c.profil, attribution: att);
          await _afficherCode(aff, etiquette: c.etiquette, code: r.code, profilPoste: c.profil, utilisateur: c.utilisateurLibelle,
              reemettre: () => _reemettre(s, aff, r.ref, par, emettre, mobile: false));
        }
      }

      await emettre();
    } catch (e) {
      if (aff.disponible) await afficherRefusEmissionCode(aff.contexte, e, mobile: c.role == 'mobile');
    }
    await actualiser();
  }

  /// RÉÉMETTRE un code non lu (25/11/2026) : l'ancien est annulé (il reste au registre, RG-14), un nouveau est émis avec la même attribution et affiché ; jamais l'ancien.
  Future<void> _reemettre(SourceMra s, AffichageCodeStable aff, String? ref, String par, Future<void> Function() emettre, {required bool mobile}) async {
    try {
      if (ref != null) await s.appairage('POST', '/admin/code/annuler', {'ref': ref, 'motif': 'Code non lu à son affichage : réémis', 'par': par});
      await emettre();
    } catch (e) {
      if (aff.disponible) await afficherRefusEmissionCode(aff.contexte, e, mobile: mobile);
    }
  }

  /// LOT F (ADR-0010) : la CLÉ D'APPAIRAGE d'un poste HORS DU BÂTIMENT (il ne joint jamais la mère en réseau local). La mère la tire pour un code de poste en attente et déclare le
  /// code au relais ; la clé s'affiche UNE fois, avec l'adresse du relais (le code, lui, s'est affiché à son émission). Refus nommé (relais non configuré, code utilisé…).
  Future<void> _cleHorsBatiment({required String ref, required String etiquette, String? code}) async {
    final s = source;
    if (s == null) return;
    final Map<String, Object?> r;
    try {
      r = await s.appairage('POST', '/admin/code-relais', {'ref': ref, 'par': _par});
    } catch (e) {
      if (mounted) ToastsSigh.afficher(context, phraseRefusAppairage(e), type: TypeToast.erreur);
      return;
    }
    if (!mounted) return;
    final cle = '${r['cle'] ?? ''}';
    final adresse = '${r['adresse'] ?? ''}';
    final c = ContexteEcran.of(context);
    await afficherModale<void>(context,
        titre: 'Poste hors du bâtiment',
        sousTitre: etiquette,
        taille: TailleModale.sm,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Sur le poste, à « Rejoindre une clinique existante », choisir « Par le relais (Internet) » et saisir :', style: styleMraPetit),
          const SizedBox(height: 8),
          Text('Adresse du relais : $adresse', key: const Key('mra-relais-adresse')),
          if (code != null) Text('Code d’appairage : $code', key: const Key('mra-relais-code')),
          if (code == null) const Text('Code d’appairage : celui affiché à son émission (il ne se réaffiche pas).', style: styleMraPetit),
          const SizedBox(height: 8),
          const Text('Clé d’appairage :'),
          SelectableText(cle, key: const Key('mra-cle-appairage'), style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          const SizedBox(height: 8),
          const Text('La clé ne s’affiche qu’une fois et ne sert qu’avec ce code. Ne jamais l’envoyer par messagerie : la remettre en main propre ou la dicter. La mère valide l’appairage quand elle relève le relais.',
              key: Key('mra-cle-unique'), style: styleMraPetit),
        ]),
        pied: (fermer) => [
              BoutonSigh(
                  key: const Key('mra-cle-copier'),
                  libelle: 'Copier la clé',
                  icone: LucideIcons.copy,
                  variante: VarianteBouton.secondaire,
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: cle));
                    if (context.mounted) ToastsSigh.afficher(context, 'Clé copiée.', type: TypeToast.succes);
                  }),
              BoutonSigh(
                  key: const Key('mra-cle-imprimer'),
                  libelle: 'Imprimer',
                  icone: LucideIcons.printer,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => afficherApercu(
                      context,
                      PieceA4(
                          titre: 'Appairage d’un poste hors du bâtiment',
                          sousTitre: etiquette,
                          reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
                          utilisateur: _par,
                          edite: c.aujourdhui,
                          cartouche: [('Appareil', etiquette), ('Type', 'Poste fileul (par le relais)'), ('Adresse du relais', adresse)],
                          blocs: [
                            if (code != null) BlocTexte('Code : $code', gras: true),
                            BlocTexte('Clé d’appairage : $cle', gras: true),
                            const BlocTexte('À saisir sur le poste, « Rejoindre une clinique existante », « Par le relais (Internet) ». Usage unique. Ne pas transmettre par messagerie.'),
                          ]))),
              BoutonSigh(libelle: 'Fermer', onPressed: fermer),
            ]);
  }

  /// TOURNER LA CLÉ (ADR-0010) d'un poste relié au relais : soupçon de fuite, rotation périodique. La mère tire une clé neuve, la bascule se fait à un rang annoncé ; rien ne se perd.
  /// Journalisé (« appareil modifié : clé du relais tournée ») et annoncé à la cloche des rôles qui gèrent l'appairage.
  Future<void> _tournerCle(Appareil a) async {
    final ok = await confirmerSigh(context,
        titre: 'Tourner la clé de ce poste ?',
        message:
            '« ${a.etiquette.isEmpty ? a.uuid : a.etiquette} » recevra une clé d’appareil neuve par sa boîte du relais. Ses saisies continuent ; l’ancienne clé reste lisible pour ce qui est déjà en route.',
        libelleOk: 'Tourner la clé');
    if (!ok || !mounted) return;
    await _geste('/admin/appareil/tourner-cle', {'uuid': a.uuid, 'par': _par}, ok: 'Clé tournée : le poste la reçoit à son prochain échange avec le relais.');
  }

  /// CHANGER DE RELAIS (ADR-0010 : déplacement vers un autre hébergement). Nouvelle adresse et secret de la mère du NOUVEAU relais ; la mère l'éprouve d'abord (rien ne change s'il
  /// refuse) ; puis chaque appareil passé par le relais est « À réappairer » (ses données locales sont gardées). Les postes qui joignent la mère se relient seuls ; les téléphones et
  /// les postes hors du bâtiment reçoivent un nouveau code. Le service de la mère doit être redémarré ensuite (sauvegarde hors site).
  Future<void> _changerRelais(String actuel) async {
    final adresse = TextEditingController(text: 'https://');
    final secret = TextEditingController();
    final ok = await afficherModale<bool>(context,
        titre: 'Changer de relais',
        sousTitre: actuel.isEmpty ? 'Aucun relais en vigueur' : 'Relais actuel : $actuel',
        taille: TailleModale.sm,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(key: const Key('mra-relais-nouveau'), controller: adresse, decoration: const InputDecoration(labelText: 'Adresse du nouveau relais (sécurisée, en https)')),
          const SizedBox(height: 8),
          TextField(key: const Key('mra-relais-secret'), controller: secret, obscureText: true, decoration: const InputDecoration(labelText: 'Secret de la mère du nouveau relais (RELAIS_SECRET_MERE)')),
          const SizedBox(height: 12),
          const NoteSigh(
              'Le nouveau relais est éprouvé d’abord : s’il refuse, rien ne change. Ensuite, chaque poste et chaque téléphone passé par le relais est « À réappairer » : leurs données locales sont gardées. Les postes qui joignent la mère en réseau local se relient seuls ; les téléphones et les postes hors du bâtiment demandent un nouveau code. Redémarrer ensuite le service de la mère.',
              icone: LucideIcons.triangleAlert,
              ton: TonSigh.attention),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(key: const Key('mra-relais-confirmer'), libelle: 'Changer de relais', variante: VarianteBouton.danger, onPressed: () => Navigator.of(context).pop(true)),
            ]);
    // Les contrôleurs ne sont pas libérés ici : la modale se ferme encore (animation) ; ils suivent l'écran.
    final a = adresse.text.trim();
    final sec = secret.text;
    if (ok != true || !mounted) return;
    final s = source;
    if (s == null) return;
    try {
      final r = await s.appairage('POST', '/admin/relais/changer', {'adresse': a, 'secret': sec, 'par': _par});
      if (mounted) {
        ToastsSigh.afficher(context, 'Relais changé : ${r['a_reappairer'] ?? 0} appareil(s) à réappairer. Redémarrer le service de la mère.', type: TypeToast.succes);
      }
    } catch (e) {
      if (mounted) ToastsSigh.afficher(context, phraseRefusAppairage(e), type: TypeToast.erreur);
    }
    await actualiser();
  }

  Future<void> _appairer({required bool mobile}) async {    final s = source;
    if (s == null) return;
    final String etiquette;
    String profil = '';
    String? fonction;
    String? service;
    String? profilPoste;
    UtilisateurAppairable? utilisateur;
    final matrice = ContexteEcran.of(context).donnees?.matrice;
    if (mobile) {
      // E1600 : le profil et la fonction sont affectés ICI, par le code ; le téléphone ne les déclare plus.
      final a = await demanderAffectationMobile(context, utilisateurs: _utilisateurs());
      if (a == null || !mounted) return;
      etiquette = a.etiquette;
      profil = a.profil;
      fonction = a.fonction;
      service = a.service;
      utilisateur = a.utilisateur;
    } else {
      final a = await demanderAffectationPoste(context, matrice: matrice, utilisateurs: _utilisateurs());
      if (a == null || !mounted) return;
      etiquette = a.etiquette;
      profilPoste = a.profil;
      utilisateur = a.utilisateur;
      final archive = refusProfilArchive(matrice, profilPoste);
      if (archive != null) {
        ToastsSigh.afficher(context, archive, type: TypeToast.erreur);
        return;
      }
    }
    final par = _par;
    final att = corpsAttribution(utilisateur: utilisateur, par: par);
    // Capturé AVANT l'émission (25/11/2026) : l'écran peut être rafraîchi pendant que la mère émet (un mobile attend le relais) ; le code s'affiche quand même.
    final aff = AffichageCodeStable.capturer(context);
    Future<void> emettre() async {
      if (mobile) {
        final r = await s.codeMobileEmis(etiquette, profil: profil, fonction: fonction, service: service, attribution: att);
        await _afficherCode(aff, etiquette: etiquette, code: r.code, cle: r.cle, profil: profil, fonction: fonction, utilisateur: utilisateur?.libelle,
            reemettre: () => _reemettre(s, aff, r.ref, par, emettre, mobile: true));
      } else {
        final r = await s.codeAppareilEmis(etiquette, profil: profilPoste, attribution: att);
        await _afficherCode(aff, etiquette: etiquette, code: r.code, profilPoste: profilPoste, utilisateur: utilisateur?.libelle, ref: r.ref,
            reemettre: () => _reemettre(s, aff, r.ref, par, emettre, mobile: false));
      }
    }

    try {
      await emettre();
      await actualiser();
    } catch (e) {
      // Le refus reste à l'écran (code, motif, geste) ; le tableau est relu pour que la ligne d'un code annulé s'affiche avec son motif, jamais muette.
      if (aff.disponible) await afficherRefusEmissionCode(aff.contexte, e, mobile: mobile);
      await actualiser();
    }
  }

  /// L'AFFICHAGE UNIQUE du code (il ne se relit jamais ensuite : la mère n'en garde que la référence au tableau), avec Copier et Imprimer.
  /// 25/11/2026 : la fenêtre s'ouvre depuis [aff], capturé AVANT l'émission (navigateur racine) : un écran rafraîchi pendant l'émission ne la fait plus sauter en silence.
  Future<void> _afficherCode(AffichageCodeStable aff,
      {required String etiquette, required String code, String? cle, String profil = '', String? fonction, String? profilPoste, String? utilisateur, String? ref, Future<void> Function()? reemettre}) async {
    final c = aff.contexteEcran;
    final matrice = c?.donnees?.matrice;
    final par = c == null ? '' : (c.utilisateur.isNotEmpty ? c.utilisateur : c.role);
    final aujourdhui = c?.aujourdhui ?? DateTime.now();
    final adresseRelais = _etat.valeur?.relaisAdresse ?? '';
    final relais = adresseRelais.isNotEmpty;
    // Défaut 5 de l'essai du 25/11/2026 : le QR porte ce que le téléphone saisit (code, clé exacte, relais) ; il ne se journalise jamais.
    final texteQr = cle == null ? null : mobTexteQrAppairage(code: code, cle: cle, relais: adresseRelais);
    await aff.afficher(
        titre: 'Code d’appairage',
        sousTitre: etiquette,
        reemettre: reemettre,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText(code, key: const Key('mra-code'), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: 4)),
          Text(repPhraseValiditeCode(), key: const Key('mra-validite'), style: styleMraPetit),
          const Text('Le code ne s’affiche qu’une fois : le noter, le copier ou l’imprimer maintenant.', key: Key('mra-affichage-unique'), style: styleMraPetit),
          if (utilisateur != null) Text('Attribué à : $utilisateur.', key: const Key('mra-attribue'), style: styleMraPetit),
          if (cle == null && profilPoste != null)
            Text('Ce code appaire un poste au profil : ${libelleProfilPoste(matrice, profilPoste)}.', key: const Key('mra-affectation-poste'), style: styleMraPetit),
          if (cle != null) ...[
            Text('Ce code appaire : ${profil == 'reception' ? libelleProfilMobile(profil) : '${libelleProfilMobile(profil)}, ${mobLibelleFonction(fonction ?? '')}'}.',
                key: const Key('mra-affectation'), style: styleMraPetit),
            const SizedBox(height: 12),
            const Text('Clé de la clinique à saisir sur le téléphone (ne jamais l’envoyer par messagerie) :'),
            const SizedBox(height: 6),
            CleLisible(cle, key: const Key('mra-cle')),
            const SizedBox(height: 4),
            const Text('Par groupes de 4 caractères, à saisir sans les espaces ; chiffres en bleu, zéro barré. « Copier la clé » copie la clé exacte.',
                key: Key('mra-cle-lecture'), style: styleMraPetit),
            const SizedBox(height: 12),
            Center(child: QrCodeSigh(texteQr!, key: const Key('mra-qr-cle'), taille: 200, libelle: 'QR du code d’appairage et de la clé de la clinique')),
            const SizedBox(height: 4),
            const Text(
                'Le QR porte le code, la clé et l’adresse du relais. L’application du téléphone n’a pas de lecteur de QR : le lire avec l’appareil photo du téléphone, copier le texte, puis le coller dans « Texte du QR » de l’écran d’appairage.',
                key: Key('mra-qr-mode'),
                style: styleMraPetit),
          ],
        ]),
        // Copier, Imprimer et Fermer disent que le code a été LU ; ils agissent depuis le contexte de la fenêtre (jamais celui de l'écran, qui a pu être rafraîchi).
        pied: (noter) => [
              // Lot F : un POSTE hors du bâtiment s'appaire par le relais seul ; la clé d'appairage se demande ici, une fois (relais configuré).
              if (cle == null && ref != null && relais)
                BoutonSigh(
                    key: const Key('mra-hors-batiment'),
                    libelle: 'Poste hors du bâtiment',
                    icone: LucideIcons.globe,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => _cleHorsBatiment(ref: ref, etiquette: etiquette, code: code)),
              Builder(
                  builder: (ctx) => BoutonSigh(
                      key: const Key('mra-copier'),
                      libelle: 'Copier',
                      icone: LucideIcons.copy,
                      variante: VarianteBouton.secondaire,
                      onPressed: () async {
                        noter();
                        await Clipboard.setData(ClipboardData(text: code));
                        if (ctx.mounted) ToastsSigh.afficher(ctx, 'Code copié.', type: TypeToast.succes);
                      })),
              if (cle != null)
                Builder(
                    builder: (ctx) => BoutonSigh(
                        key: const Key('mra-copier-cle'),
                        libelle: 'Copier la clé',
                        icone: LucideIcons.keyRound,
                        variante: VarianteBouton.secondaire,
                        onPressed: () async {
                          noter();
                          await Clipboard.setData(ClipboardData(text: mobCleSansEspaces(cle)));
                          if (ctx.mounted) ToastsSigh.afficher(ctx, 'Clé copiée.', type: TypeToast.succes);
                        })),
              Builder(
                  builder: (ctx) => BoutonSigh(
                      key: const Key('mra-imprimer'),
                      libelle: 'Imprimer',
                      icone: LucideIcons.printer,
                      variante: VarianteBouton.secondaire,
                      onPressed: () {
                        noter();
                        afficherApercu(
                            ctx,
                            PieceA4(
                                titre: 'Code d’appairage',
                                sousTitre: etiquette,
                                reference: PieceA4.reference_(aujourdhui, ImpressionPoste.prochainNumero()),
                                utilisateur: par,
                                edite: aujourdhui,
                                cartouche: [
                                  ('Appareil', etiquette),
                                  ('Type', cle == null ? 'Poste fileul' : 'Mobile'),
                                  if (utilisateur != null) ('Utilisateur système', utilisateur),
                                  ('Validité', repPhraseValiditeCode()),
                                ],
                                blocs: [
                                  BlocTexte(code, gras: true),
                                  const BlocTexte('Code à usage unique, à saisir sur l’appareil (« Rejoindre une clinique » pour un poste). Ne pas le transmettre par messagerie.'),
                                  // Le téléphone : la clé par groupes de 4 et le QR (code, clé, relais), comme à l'écran.
                                  if (cle != null) BlocTexte('Clé de la clinique : ${mobGroupesCle(cle).join(' ')}', gras: true),
                                  if (texteQr != null)
                                    BlocQr(texteQr,
                                        legende: 'QR : code, clé de la clinique${relais ? ' et adresse du relais' : ''}. Le lire avec l’appareil photo du téléphone, copier le texte et le coller dans « Texte du QR » de l’écran d’appairage.'),
                                ]));
                      })),
              Builder(
                  builder: (ctx) => BoutonSigh(
                      libelle: 'Fermer',
                      onPressed: () {
                        noter();
                        Navigator.of(ctx).pop();
                      })),
            ]);
  }

  ({String etat, TonSigh ton}) _etatCode(CodeEnAttente c) {
    // Un code n'a pas de durée de validité (Direction, 03/12/2026) : « Code émis » seul, jusqu'à son usage ou son annulation.
    final e = appEtatCode(annule: c.annule);
    return switch (e) {
      appEtatCodeAnnule => (etat: appLibelleEtat(e), ton: TonSigh.neutre),
      _ => (etat: appLibelleEtat(e), ton: TonSigh.info),
    };
  }

  @override
  Widget build(BuildContext context) {
    final matrice = ContexteEcran.of(context).donnees?.matrice;
    final e = _etat.valeur;
    final actifs = e?.appareils.where((a) => !a.revoque).toList();
    final noms = [for (final a in e?.appareils ?? const <Appareil>[]) (uuid: a.uuid, etiquette: a.etiquette)];
    final ecriture = peutEcrire;
    final gerer = _peutGerer;
    final accuses = e == null || e.marqueResync == null ? null : mraAccuses([for (final a in actifs!) a.uuid], e.acksResync);
    Map<String, Object?> ligneCode(String id, CodeEnAttente c) {
      final et = _etatCode(c);
      return {
        'id': id,
        'brut': c,
        'appareil': c.etiquette.isEmpty ? 'Appareil sans nom' : c.etiquette,
        'type': _type(c.role),
        'utilisateur': c.utilisateurLibelle ?? 'Aucun (partagé)',
        'fonction': c.role == 'mobile' ? libelleFonctionMobile(c.profil, c.fonction) : libelleProfilPoste(matrice, c.profil),
        'emis': c.creeLe == null ? 'date inconnue' : dateHeureMra(c.creeLe!),
        'appaire': 'pas encore',
        'premiere': '—',
        'mdp': '—',
        'contact': 'jamais',
        'chemin': '—',
        'retard': '—',
        'horloge': 'inconnue',
        'version': nonDisponible,
        'detail': c.annule ? 'Motif : ${c.motif ?? 'non précisé'}' : '—',
        if (c.annule) 'motifEtat': 'Motif : ${c.motif ?? 'non précisé'}',
        'etat': et.etat,
        'ton': et.ton,
      };
    }

    return corps([
      grilleKpi([
        kpiMra('Appareils actifs', actifs?.length, icone: LucideIcons.monitorSmartphone),
        kpiMra('Postes fileuls', actifs?.where((a) => a.role == 'fileul').length, icone: LucideIcons.monitor),
        kpiMra('Mobiles', actifs?.where((a) => a.role == 'mobile').length, icone: LucideIcons.smartphone),
        kpiMra('Codes en attente', e?.codes.length, icone: LucideIcons.keyRound),
      ]),
      Wrap(spacing: 8, runSpacing: 8, children: [
          if (ecriture && gerer) BoutonSigh(libelle: 'Appairer un poste', icone: LucideIcons.monitor, onPressed: () => _appairer(mobile: false)),
          if (ecriture && gerer) BoutonSigh(libelle: 'Appairer un mobile', icone: LucideIcons.smartphone, variante: VarianteBouton.secondaire, onPressed: () => _appairer(mobile: true)),
          if (ecriture) BoutonSigh(libelle: 'Renvoyer vers tous', icone: LucideIcons.refreshCw, variante: VarianteBouton.secondaire, onPressed: _renvoyer),
          if (ecriture && gerer && e != null) BoutonSigh(key: const Key('mra-changer-relais'), libelle: 'Changer de relais', icone: LucideIcons.globe, variante: VarianteBouton.secondaire, onPressed: () => _changerRelais(e.relaisAdresse)),
          BoutonSigh(
              key: const Key('mra-actualiser'),
              libelle: 'Actualiser',
              icone: LucideIcons.refreshCw,
              variante: VarianteBouton.secondaire,
              onPressed: () async {
                await actualiser();
                // Une lecture refusée ou sans réponse ne se dit pas « actualisé » : le refus est nommé (code, motif, geste).
                if (mounted) ToastsSigh.afficher(context, panne ?? 'Tableau des appareils actualisé.', type: panne == null ? TypeToast.succes : TypeToast.erreur);
              }),
        ]),
      // ADR-0010 : après un changement de relais, les appareils à réappairer sont dits (leurs données locales sont gardées).
      if (e != null && e.aReappairer.isNotEmpty)
        NoteSigh(
            'À réappairer après le changement de relais : ${e.aReappairer.map((u) => nomAppareil(u, noms)).join(', ')}. Un poste qui joint la mère en réseau local se relie seul ; sinon, lui donner un nouveau code (et, hors du bâtiment, une clé d’appairage).',
            key: const Key('mra-a-reappairer'),
            ton: TonSigh.attention),
      // ALERTE DE SILENCE PAR POSTE (24/11/2026, lot G) : le relais dit qui ne donne plus signe au-delà du délai de son type ; la ligne s'efface d'elle-même au retour de l'appareil.
      if (e != null && e.silences.isNotEmpty)
        NoteSigh(
            'Silencieux au relais : ${e.silences.entries.map((s) => '${nomAppareil(s.key, noms)} (${s.value.dernierSigne == null ? 'jamais vu' : 'dernier signe ${ageDepuis(DateTime.fromMillisecondsSinceEpoch(s.value.dernierSigne!), maintenant())}'}, délai ${s.value.seuilMin} min)').join(', ')}. Vérifier qu’il est allumé et relié ; l’alerte s’efface d’elle-même à son retour.',
            key: const Key('mra-silencieux'),
            ton: TonSigh.attention),
      if (e != null && e.derives.isNotEmpty)
        NoteSigh('Horloge à vérifier (dérive supérieure à 2 min) : ${e.derives.map((u) => nomAppareil(u, noms)).join(', ')}.', ton: TonSigh.attention),
      if (accuses != null)
        NoteSigh(
            'Dernier renvoi vers tous : ${accuses.recus.length} accusé(s) sur ${accuses.recus.length + accuses.attendus.length}'
            '${accuses.attendus.isEmpty ? '.' : ' ; en attente : ${accuses.attendus.map((u) => nomAppareil(u, noms)).join(', ')} (un poste éteint acquittera à sa reconnexion).'}',
            ton: accuses.attendus.isEmpty ? TonSigh.succes : TonSigh.info),
      sectionMra(
          'Appairage des postes et des mobiles',
          tableauMra(
            colonnes: [
              const ColonneTableau(cle: 'appareil', libelle: 'Appareil'),
              const ColonneTableau(cle: 'type', libelle: 'Type'),
              const ColonneTableau(cle: 'utilisateur', libelle: 'Utilisateur système'),
              const ColonneTableau(cle: 'fonction', libelle: 'Profil et fonction', triable: false),
              // Le motif d'un code annulé ou d'une révocation est un REFUS NOMMÉ : il se lit sous l'état, colonnes secondaires masquées ou non.
              ColonneTableau(
                  cle: 'etat',
                  libelle: 'État',
                  triable: false,
                  rendu: (_, l) => l['motifEtat'] == null
                      ? BadgeSigh('${l['etat']}', ton: l['ton'] as TonSigh)
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          BadgeSigh('${l['etat']}', ton: l['ton'] as TonSigh),
                          const SizedBox(height: 4),
                          Text('${l['motifEtat']}', key: const Key('mra-motif-etat'), style: styleMraPetit),
                        ]),
                  texte: (l) => l['motifEtat'] == null ? '${l['etat']}' : '${l['etat']} (${l['motifEtat']})'),
              const ColonneTableau(cle: 'emis', libelle: 'Code émis le', triable: false),
              const ColonneTableau(cle: 'appaire', libelle: 'Appairé le', triable: false),
              // L'UTILISATEUR ATTRIBUÉ (24/11/2026) : sa première connexion sur l'appareil et « mot de passe défini » ; jamais le secret.
              const ColonneTableau(cle: 'premiere', libelle: 'Première connexion', triable: false),
              const ColonneTableau(cle: 'mdp', libelle: 'Mot de passe défini', triable: false),
              const ColonneTableau(cle: 'detail', libelle: 'Motif', triable: false),
              const ColonneTableau(cle: 'contact', libelle: 'Dernier échange', triable: false),
              // Décision du 24/11/2026 : le chemin du dernier échange d'un poste (réseau local d'abord, relais en secours).
              const ColonneTableau(cle: 'chemin', libelle: 'Chemin', triable: false),
              const ColonneTableau(cle: 'retard', libelle: 'Retard', droite: true),
              const ColonneTableau(cle: 'horloge', libelle: 'Horloge', triable: false),
              const ColonneTableau(cle: 'version', libelle: 'Version', triable: false),
            ],
            lignes: [
              // Les codes ÉMIS et pas encore saisis : la ligne existe dès l'émission, « Code émis » (jamais le code).
              for (final (i, c) in (e?.codes ?? const <CodeEnAttente>[]).indexed) ligneCode('code:${c.ref ?? i}', c),
              for (final a in e?.appareils ?? const <Appareil>[])
                {
                  'id': a.uuid,
                  'brut': a,
                  'appareil': a.etiquette.isEmpty ? a.uuid : a.etiquette,
                  'type': _type(a.role),
                  'utilisateur': a.utilisateurLibelle ?? 'Aucun (partagé)',
                  'fonction': '${a.role == 'mobile' ? libelleFonctionMobile(a.profil, a.fonction) : libelleProfilPoste(matrice, a.profil)}'
                      '${a.profilVersion == null || a.role == 'mobile' ? '' : ' (version du ${dateHeureMra(a.profilVersion!)})'}',
                  'emis': '—',
                  'appaire': a.appaireLe == null ? 'date inconnue' : dateHeureMra(a.appaireLe!),
                  'premiere': (a.utilisateur ?? '').isEmpty ? '—' : (a.premiereConnexion == null ? 'pas encore' : dateHeureMra(a.premiereConnexion!)),
                  'mdp': (a.utilisateur ?? '').isEmpty ? '—' : uaLibelleMotDePasseDefini(a.motDePasseDefini),
                  'detail': a.revoque
                      ? '${a.revoqueLe == null ? 'Date non renseignée' : 'Le ${dateHeureMra(a.revoqueLe!)}'} : ${a.motifRevocation ?? 'motif non renseigné'}'
                      : (e!.aReappairerPin.contains(a.uuid) ? appMessageAReappairerPin : '—'),
                  'contact': ageDepuis(a.dernierContact, maintenant()),
                  'chemin': a.role == 'mobile' ? 'Relais' : switch (e!.chemins[a.uuid]) { 'local' => 'Réseau local', 'relais' => 'Relais', _ => 'jamais échangé' },
                  'retard': mraRetard(e!.seqMax, a.derniereSeq),
                  'horloge': a.dernierContact == null
                      ? 'inconnue'
                      : e.derives.contains(a.uuid)
                          ? 'À vérifier (écart ${(a.deriveMs / 60000).round()} min)'
                          : 'Conforme',
                  'version': a.version ?? nonDisponible,
                  if (a.revoque) 'motifEtat': 'Motif : ${a.motifRevocation ?? 'motif non renseigné'}',
                  'etat': a.revoque
                      ? appLibelleEtat(appEtatRevoque)
                      : e.aReappairer.contains(a.uuid)
                          ? 'À réappairer'
                          : e.silences.containsKey(a.uuid)
                          ? 'Silencieux'
                          : (e.bloques.contains(a.uuid)
                              ? appLibelleEtat(appEtatBloque)
                              : e.aReappairerPin.contains(a.uuid)
                                  ? appLibelleEtat(appEtatAReappairerPin)
                                  : appLibelleEtat(appEtatAppaire)),
                  'ton': a.revoque ? TonSigh.danger : (e.aReappairer.contains(a.uuid) || e.silences.containsKey(a.uuid) || e.bloques.contains(a.uuid) || e.aReappairerPin.contains(a.uuid) ? TonSigh.attention : TonSigh.succes),
                },
              // Les codes jamais utilisés et ANNULÉS : ils restent au registre (RG-14).
              for (final (i, c) in (e?.codesClos ?? const <CodeEnAttente>[]).indexed) ligneCode('clos:${c.ref ?? i}', c),
            ],
            messageVide: e == null ? 'Appareils $nonDisponible.' : 'Aucun appareil appairé.',
            indiceVide: e == null ? 'Le service de la mère ne répond pas.' : 'Appairer un poste ou un mobile pour commencer.',
            nomExport: 'appareils',
            triInitial: 'appareil',
            colonnesMasquees: _colonnesMasquees,
            alChangerColonnes: (c) => _colonnesMasquees = c,
            actionsLigne: ecriture
                ? (ctx, l) {
                    final b = l['brut'];
                    if (b is CodeEnAttente) {
                      if (!gerer || b.ref == null) return const <Widget>[];
                      final enAttente = !b.annule;
                      return [
                        if (enAttente) BoutonSigh(libelle: 'Modifier', taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _modifierCode(b)),
                        if (enAttente && b.role != 'mobile' && e!.relaisAdresse.isNotEmpty)
                          BoutonSigh(libelle: 'Clé hors du bâtiment', taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _cleHorsBatiment(ref: b.ref!, etiquette: b.etiquette)),
                        BoutonSigh(libelle: 'Régénérer', taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _regenerer(b)),
                        if (enAttente) BoutonSigh(libelle: 'Annuler le code', taille: TailleBouton.sm, variante: VarianteBouton.danger, onPressed: () => _annuler(b)),
                        if (!enAttente) BoutonSigh(libelle: 'Retirer de la liste', taille: TailleBouton.sm, variante: VarianteBouton.danger, onPressed: () => _retirer(b)),
                      ];
                    }
                    if (b is! Appareil) return const <Widget>[];
                    return [
                      if (!b.revoque && e!.bloques.contains(b.uuid))
                        BoutonSigh(libelle: 'Débloquer', taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => geste((x) => x.debloquer(b.uuid), ok: 'Appareil débloqué.')),
                      if (!b.revoque && gerer) BoutonSigh(libelle: 'Modifier', taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _modifierAppareil(b)),
                      if (!b.revoque && gerer && b.role == 'fileul' && e!.relaisAdresse.isNotEmpty)
                        BoutonSigh(libelle: 'Tourner la clé', taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _tournerCle(b)),
                      if (!b.revoque && gerer) BoutonSigh(libelle: 'Révoquer', taille: TailleBouton.sm, variante: VarianteBouton.danger, onPressed: () => _revoquer(b)),
                    ];
                  }
                : null,
          )),
      carteGestes([
        ('Appairer un poste, Appairer un mobile', 'génère un code à usage unique ATTRIBUÉ à un utilisateur système (son rôle est le profil du poste), affiché une seule fois (Copier, Imprimer) ; durée de validité choisie ou réglée par la clinique.'),
        ('Modifier', 'un code en attente : nom, utilisateur, profil ; un appareil appairé : nom, utilisateur, profil (nouvelle version datée, reçue à son prochain échange).'),
        ('Régénérer, Annuler le code', 'un nouveau code remplace l’ancien (annulé) ; un code annulé reste au registre.'),
        ('Révoquer', 'motif obligatoire ; l’appareil est coupé à son prochain échange ; ses données locales sont conservées ; la ligne reste (aucune suppression).'),
        ('Poste hors du bâtiment, Clé hors du bâtiment', 'pour un code de poste en attente : une clé d’appairage affichée une fois avec l’adresse du relais ; le poste s’appaire par le relais seul, la mère valide à sa relève.'),
        ('Tourner la clé', 'une clé d’appareil neuve pour un poste relié au relais (soupçon de fuite, rotation) ; journalisée et annoncée à la cloche.'),
        ('Changer de relais', 'nouvelle adresse et secret, nouveau relais éprouvé d’abord ; chaque appareil passé par le relais devient « À réappairer », ses données locales sont gardées ; journalisé et annoncé à la cloche.'),
        ('Notifications', 'chaque événement (code émis, modifié, annulé ; appareil appairé, modifié, révoqué ; échec d’appairage) est écrit au journal et annoncé à la cloche des rôles qui gèrent l’appairage.'),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// mere-conflits
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranMraConflits extends EcranMra {
  const EcranMraConflits({super.key, super.source, super.intervalle, super.maintenant});
  @override
  String get titre => 'Conflits et doublons';
  @override
  String get description =>
      'Ce que la mère ne peut pas trancher seule : même champ modifié sur deux postes, homonymes créés hors ligne.';
  @override
  List<(String, String)> get voisins => const [
        ('mere-supervision', 'Supervision'),
        ('mere-appareils', 'Appareils et appairage'),
      ];
  @override
  State<EcranMraConflits> createState() => _EtatConflits();
}

class _EtatConflits extends EtatEcranMra<EcranMraConflits> {
  LectureMra<List<Conflit>> _conflits = const LectureMra(null);
  LectureMra<EtatMere> _etat = const LectureMra(null);

  @override
  Future<void> charger() async {
    _conflits = await lire((s) => s.tousLesConflits());
    _etat = await lire((s) => s.etat());
  }

  String _decrire(Object? v) => v == null ? 'vide' : (v is String ? v : '$v');

  String _decision(Conflit c) => switch (c.decision) {
        'a' => c.estDoublon ? 'Classé sans fusion' : 'Version A conservée',
        'b' => 'Version B retenue',
        _ => 'Tranché',
      };

  Widget _boutons(Conflit c) => Wrap(spacing: 6, runSpacing: 6, children: [
        if (c.estDoublon)
          BoutonSigh(
              libelle: 'Ce n’est pas un doublon',
              taille: TailleBouton.sm,
              variante: VarianteBouton.secondaire,
              onPressed: () => geste((s) => s.trancher(c.id, 'a'), ok: 'Classé sans fusion.'))
        else ...[
          BoutonSigh(libelle: 'Garder A', taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => geste((s) => s.trancher(c.id, 'a'), ok: 'Version A conservée.')),
          BoutonSigh(libelle: 'Garder B', taille: TailleBouton.sm, onPressed: () => geste((s) => s.trancher(c.id, 'b'), ok: 'Version B retenue.')),
        ],
      ]);

  @override
  Widget build(BuildContext context) {
    final tous = _conflits.valeur;
    final ouverts = tous?.where((c) => c.etat == 'ouvert').toList();
    final tranches = tous?.where((c) => c.etat != 'ouvert').toList();
    final rep = ouverts == null ? null : mraRepartirConflits(ouverts.map((c) => c.champ));
    final noms = [for (final a in _etat.valeur?.appareils ?? const <Appareil>[]) (uuid: a.uuid, etiquette: a.etiquette)];
    final ecriture = peutEcrire;
    return corps([
      grilleKpi([
        kpiMra('Ouverts', ouverts?.length, ton: ouverts == null || ouverts.isEmpty ? TonSigh.succes : TonSigh.attention, icone: LucideIcons.gitCompare),
        kpiMra('Doublons possibles', rep?.doublons, icone: LucideIcons.copy),
        kpiMra('Tranchés (30 j)', null,
            indice: tranches == null
                ? null
                : 'la mère ne date pas la décision ; ${tranches.length} tranché(s) au total'),
      ]),
      CarteSigh(
          titre: 'À arbitrer',
          sansRemplissage: true,
          child: tableauMra(
            colonnes: [
              const ColonneTableau(cle: 'num', libelle: 'N°', droite: true),
              const ColonneTableau(cle: 'fiche', libelle: 'Fiche'),
              const ColonneTableau(cle: 'champ', libelle: 'Champ'),
              const ColonneTableau(cle: 'a', libelle: 'Version A', triable: false),
              const ColonneTableau(cle: 'b', libelle: 'Version B', triable: false),
              const ColonneTableau(cle: 'origine', libelle: 'Origine'),
              const ColonneTableau(cle: 'decision', libelle: 'Décision', triable: false),
            ],
            lignes: [
              for (final c in ouverts ?? const <Conflit>[])
                {
                  'id': c.id,
                  'brut': c,
                  'num': c.id,
                  'fiche': '${c.collection} / ${c.fiche}',
                  'champ': c.estDoublon ? 'doublon possible' : c.champ,
                  'a': _decrire(c.a),
                  'b': _decrire(c.b),
                  'decision': 'À arbitrer',
                  'origine': c.appareil == null || c.appareil!.isEmpty ? nonDisponible : nomAppareil(c.appareil!, noms),
                }
            ],
            messageVide: tous == null ? 'Conflits $nonDisponible.' : 'Aucun conflit à régulariser.',
            indiceVide: tous == null ? 'Le service de la mère ne répond pas.' : null,
            nomExport: 'conflits',
            triInitial: 'num',
            actionsLigne: ecriture ? (ctx, l) => [_boutons(l['brut'] as Conflit)] : null,
          )),
      carteGestes([
        ('Garder A', 'conserve la version déjà enregistrée par la mère.'),
        ('Garder B', 'retient la version proposée : la mère pose une nouvelle opération signée de son nom.'),
        ('Ce n’est pas un doublon', 'classe le doublon possible sans fusion ; le code patient attribué ne change jamais.'),
        ('Fusionner à la main', '$nonDisponible depuis la console : la mère n’offre aucune route de fusion, une fusion passe par une nouvelle opération.'),
      ]),
      if (tranches != null && tranches.isNotEmpty)
        sectionMra(
            'Décisions déjà prises',
            CarteSigh(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final c in tranches.reversed.take(20))
                Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('N° ${c.id} · ${c.collection} / ${c.fiche} · ${c.estDoublon ? 'doublon possible' : c.champ} : ${_decision(c)}')),
            ]))),
    ]);
  }
}
