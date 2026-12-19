import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_parametres.dart' show seuilClinique;
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'hos_commun.dart' show jourFR;
import 'hos_soins.dart';
import 'surv_administrations.dart';

/// `m3-poste-soins` — « Mon service » (Direction, 23/11/2026) : le poste de soins infirmiers, VUE UNIQUE des patients hospitalisés d'un service (l'aile), de leurs dernières constantes, de leurs soins
/// planifiés, des ordres médicaux à exécuter et des traitements à administrer, avec les alertes.
///
/// La vue ne possède aucune donnée : elle lit `admissions`, `constantes`, `soins`, `taches`, `prescriptions` et `administrations`. Exécuter un ordre passe par le geste de la feuille de soins
/// (`EcranSoins.soinFait`) et administrer par le dialogue de l'écran « Administration des traitements » (`EcranAdministrations.dialogueAdministrer`) : mêmes refus nommés, rien n'est recopié.
/// Aucun seuil clinique n'est écrit ici : une constante hors des bornes RÉGLÉES (`constantes.bornesVitales`, Spécification Hospitalisation & Bloc du 08/12/2026) est dite par la
/// règle de l'accueil (`patAnomaliesReleve`) ; son ancienneté est dite.
///
/// Mise en page pour TABLETTE : cartes qui s'empilent (une, deux ou trois colonnes selon la largeur) et cibles tactiles d'au moins 48 px.
class EcranPosteSoins extends StatelessWidget with EcranMaquette {
  const EcranPosteSoins({super.key});

  @override
  String get titre => 'Mon service';

  @override
  String get description => 'Poste de soins : patients du service, dernières constantes, soins planifiés, ordres à exécuter et traitements à administrer.';

  @override
  String get regle =>
      'Cette vue réunit ce que les écrans de soins écrivent déjà ; elle n’ajoute aucune donnée. Un ordre se marque fait par la feuille de soins, un traitement s’administre par l’écran des administrations (premier passage à la salle de soins, suivants à l’hospitalisation). Aucune borne clinique n’est arrêtée : les constantes sont montrées avec leur ancienneté, jamais jugées normales ou anormales.';

  @override
  Widget build(BuildContext context) =>
      GardeSensible(categorie: 'hospitalisation_soins', enfant: const _Poste());
}

/// Les collections que la vue lit.
const _lues = ['admissions', 'constantes', 'soins', 'taches', 'prescriptions', 'administrations'];

/// Largeur minimale d'une carte patient ; au-dessus de deux fois cette largeur, les cartes se mettent en colonnes.
const double _largeurCarte = 400;

/// La cible tactile minimale (tablette).
const double cibleTactile = 48;

class _Poste extends StatefulWidget {
  const _Poste();

  @override
  State<_Poste> createState() => _PosteState();
}

class _PosteState extends State<_Poste> {
  String _service = '';
  String _chambre = '';
  bool _mesPatients = false;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([for (final n in _lues) m.collection(n)]),
        builder: (ctx, _) {
          final moi = acteur(c).nom;
          final tous = hosPosteSoins(
              admissions: m.collection('admissions').actives,
              constantes: m.collection('constantes').actives,
              soins: m.collection('soins').actives,
              taches: m.collection('taches').actives,
              prescriptions: m.collection('prescriptions').actives,
              administrations: m.collection('administrations').actives,
              maintenant: c.aujourdhui,
              // Une constante est périmée après N heures : réglage de clinique daté (défaut 4, à valider), jamais une constante du code.
              constantePerimeeHeures: seuilClinique(m, cleConstantePerimeeHeures, c.aujourdhui));
          final chambres = {
            for (final p in tous)
              if (_service.isEmpty || p.service == _service) p.chambre
          }.where((x) => x.isNotEmpty).toList()
            ..sort();
          final liste = [
            for (final p in tous)
              if ((_service.isEmpty || p.service == _service) && (_chambre.isEmpty || p.chambre == _chambre) && (!_mesPatients || '${p.admission['infirmier']}' == moi)) p
          ];
          final t = hosPosteSoinsTotaux(liste);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Filtres(
              services: hosServicesDeSoins(),
              chambres: chambres,
              service: _service,
              chambre: _chambre,
              mesPatients: _mesPatients,
              alService: (v) => setState(() {
                _service = v;
                _chambre = '';
              }),
              alChambre: (v) => setState(() => _chambre = v),
              alMesPatients: (v) => setState(() => _mesPatients = v),
            ),
            const SizedBox(height: 12),
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Patients du service', valeur: nombre(t.patients), icone: LucideIcons.bedDouble),
              KpiSigh(libelle: 'Ordres à exécuter', valeur: nombre(t.ordres), icone: LucideIcons.clipboardList, ton: t.ordres > 0 ? TonSigh.attention : TonSigh.neutre),
              KpiSigh(libelle: 'Traitements à administrer', valeur: nombre(t.traitements), icone: LucideIcons.pill, ton: TonSigh.info),
              KpiSigh(libelle: 'Patients avec alerte', valeur: nombre(t.alertes), icone: LucideIcons.triangleAlert, ton: t.alertes > 0 ? TonSigh.danger : TonSigh.neutre),
            ]),
            const SizedBox(height: 16),
            // LA RELÈVE DES CONSIGNES (Direction, 07/12/2026) : l'équipe sortante transmet, l'équipe suivante acquitte ; rien ne se réécrit.
            _Releve(c: c, service: _service),
            const SizedBox(height: 16),
            if (liste.isEmpty)
              const CorpsVideSigh('Aucun patient hospitalisé pour ce choix.', icone: LucideIcons.bedDouble, indice: 'Changez le service ou le filtre ci-dessus pour afficher d’autres patients.')
            else
              LayoutBuilder(builder: (ctx, w) {
                final colonnes = (w.maxWidth / _largeurCarte).floor().clamp(1, 3);
                final largeur = (w.maxWidth - (colonnes - 1) * 12) / colonnes;
                return Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final p in liste) SizedBox(width: largeur, child: _CartePatient(key: Key('poste:patient:${p.admission['id']}'), c: c, p: p)),
                ]);
              }),
          ]);
        });
  }
}

class _Filtres extends StatelessWidget {
  const _Filtres({required this.services, required this.chambres, required this.service, required this.chambre, required this.mesPatients, required this.alService, required this.alChambre, required this.alMesPatients});
  final List<String> services, chambres;
  final String service, chambre;
  final bool mesPatients;
  final ValueChanged<String> alService, alChambre;
  final ValueChanged<bool> alMesPatients;

  Widget _liste(Key k, String libelle, String valeur, List<String> options, ValueChanged<String> sur, String tous) => SizedBox(
      width: 280,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Builder(builder: (c) => Text(libelle, style: Theme.of(c).textTheme.labelMedium)),
        const SizedBox(height: 4),
        SelecteurSigh(
            key: k,
            libelle: libelle,
            recherche: false,
            valeur: options.contains(valeur) ? valeur : '',
            options: [OptionChamp('', tous), for (final o in options) OptionChamp(o)],
            surChange: sur),
      ]));

  @override
  Widget build(BuildContext context) => Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        _liste(const Key('poste:service'), 'Service', service, services, alService, 'Tous les services'),
        _liste(const Key('poste:chambre'), 'Salle (chambre)', chambre, chambres, alChambre, 'Toutes les salles'),
        ConstrainedBox(
            constraints: const BoxConstraints(minHeight: cibleTactile),
            child: FilterChip(
                key: const Key('poste:mes-patients'),
                label: const Text('Mes patients (assignés)'),
                selected: mesPatients,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                onSelected: alMesPatients)),
      ]);
}

/// Un bouton tactile : au moins 48 px de haut et de large.
Widget boutonTactile({Key? key, required String libelle, required IconData icone, required VoidCallback onPressed}) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: cibleTactile, minWidth: cibleTactile),
    child: OutlinedButton.icon(
        key: key,
        style: OutlinedButton.styleFrom(minimumSize: const Size(cibleTactile, cibleTactile), tapTargetSize: MaterialTapTargetSize.padded, padding: const EdgeInsets.symmetric(horizontal: 14)),
        onPressed: onPressed,
        icon: Icon(icone, size: 18),
        label: Text(libelle)));

String _age(Duration d) {
  if (d.inMinutes < 1) return 'à l’instant';
  if (d.inHours < 1) return 'il y a ${d.inMinutes} min';
  if (d.inDays < 2) return 'il y a ${d.inHours} h ${(d.inMinutes % 60).toString().padLeft(2, '0')}';
  return 'il y a ${d.inDays} j';
}

String _constantes(Fiche k) {
  final p = <String>[
    if (k['temperature'] != null) '${hosNum(k['temperature'] as num)} °C',
    if ('${k['tension'] ?? ''}'.isNotEmpty) 'TA ${k['tension']}',
    if (k['pouls'] != null) 'pouls ${k['pouls']}',
    if (k['fr'] != null) 'FR ${k['fr']}',
    if (k['spo2'] != null) 'SpO₂ ${k['spo2']} %',
  ];
  return p.isEmpty ? 'constantes vides' : p.join(' · ');
}

class _CartePatient extends StatelessWidget {
  const _CartePatient({super.key, required this.c, required this.p});
  final ContexteEcran c;
  final PatientPosteSoins p;

  Widget _titre(String t, {int? n}) => Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Text('${t.toUpperCase()}${n == null ? '' : ' ($n)'}', style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.6)));

  @override
  Widget build(BuildContext context) {
    final a = p.admission;
    final k = p.derniereConstante;
    final instant = k == null ? null : hosInstantConstante(k);
    final peutEcrire = c.droit.editer;
    final lignesDues = EcranAdministrations.lignesDues(c.magasin);
    return CarteSigh(
        titre: '${p.lit} — ${p.patient}',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${a['patientCode']} · ${p.service.isEmpty ? 'service non rattaché au plan' : p.service}${'${a['infirmier'] ?? ''}'.isEmpty ? '' : ' · infirmier : ${a['infirmier']}'}',
              style: const TextStyle(fontSize: 12, color: JetonsShell.slate500)),
          _titre('Dernières constantes'),
          if (k == null)
            const Text('Aucune constante enregistrée.', style: TextStyle(fontSize: 14))
          else
            Text('${_constantes(k)}${instant == null ? '' : ' — ${_age(c.aujourdhui.difference(instant))}'}', style: const TextStyle(fontSize: 14)),
          // Constantes HORS BORNES (Spécification Hospitalisation & Bloc, 08/12/2026) : les bornes réglées `constantes.bornesVitales` (température dès 38,5 °C et SpO₂ sous 92 % en
          // critique, proposé, à valider par le médecin chef) ; la règle est celle de l'accueil, une source.
          if (k != null)
            if (patAnomaliesReleve(k, reglageTexteA(c.magasin.collection(parCollectionParametres).toutes, cleBornesVitales, iso(c.aujourdhui))) case final an when an.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: BadgeSigh('Hors bornes : ${an.join(', ')}', key: Key('poste:horsbornes:${a['id']}'), ton: patAnomalieCritique(an) ? TonSigh.danger : TonSigh.attention))),
          if (p.alertes.isNotEmpty) ...[
            _titre('Alertes', n: p.alertes.length),
            for (final al in p.alertes)
              Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(LucideIcons.triangleAlert, size: 16, color: JetonsShell.slate600),
                    const SizedBox(width: 6),
                    Expanded(child: Text('${al.code} : ${al.motif} ${al.geste}', style: const TextStyle(fontSize: 13))),
                  ])),
          ],
          _titre('Ordres médicaux à exécuter', n: p.ordres.length),
          if (p.ordres.isEmpty) const Text('Aucun.', style: TextStyle(fontSize: 14)),
          for (final t in p.ordres)
            Row(children: [
              Expanded(child: Text('${t['urgent'] == true ? 'URGENT · ' : ''}${'${t['detail'] ?? ''}'.isEmpty ? t['libelle'] : t['detail']}', style: const TextStyle(fontSize: 14))),
              if (peutEcrire) boutonTactile(key: Key('poste:ordre:${t['id']}'), libelle: 'Fait', icone: LucideIcons.check, onPressed: () => EcranSoins.soinFait(context, t)),
            ]),
          _titre('Soins planifiés', n: p.soinsPlanifies.length),
          if (p.soinsPlanifies.isEmpty) const Text('Aucun.', style: TextStyle(fontSize: 14)),
          for (final s in p.soinsPlanifies) Text('${jourFR(s['date'])} ${s['heure']} — ${s['acte']}${'${s['produit'] ?? ''}'.isEmpty ? '' : ' (${s['produit']})'}', style: const TextStyle(fontSize: 14)),
          if (p.soinsPlanifies.isNotEmpty && (c.ouvre?.call('m3-soins') ?? true))
            Align(alignment: Alignment.centerLeft, child: TextButton(style: TextButton.styleFrom(minimumSize: const Size(cibleTactile, cibleTactile)), onPressed: () => c.aller('m3-soins'), child: const Text('Ouvrir la feuille de soins'))),
          _titre('Traitements à administrer', n: p.traitements.length),
          if (p.traitements.isEmpty) const Text('Aucun.', style: TextStyle(fontSize: 14)),
          for (final d in p.traitements)
            Row(children: [
              Expanded(child: Text('${d.ligne['libelle']} — passage ${d.rang}/${d.total}${d.bloque ? ' (non réglé)' : ''}', style: const TextStyle(fontSize: 14))),
              if (peutEcrire && !d.bloque)
                boutonTactile(
                    key: Key('poste:administrer:${d.prescription['id']}:${d.index}'),
                    libelle: 'Administrer',
                    icone: LucideIcons.pill,
                    onPressed: () {
                      final ligne = lignesDues.where((l) => (l['prescription'] as Fiche)['id'] == d.prescription['id'] && l['ligneIndex'] == d.index).firstOrNull;
                      if (ligne != null) EcranAdministrations.dialogueAdministrer(context, c, ligne);
                    }),
            ]),
        ]));
  }
}

/// LA RELÈVE DES CONSIGNES (Direction, 07/12/2026) : les consignes du jour (et celles non acquittées) du service choisi ; « Transmettre une consigne » (équipe, texte) et
/// « Acquitter » (par un autre agent que l'auteur). Règles : `hosConsigneReleve`, `hosAcquitterConsigne`. Les commandes sont ABSENTES sans le droit d'écrire.
class _Releve extends StatelessWidget {
  const _Releve({required this.c, required this.service});
  final ContexteEcran c;
  final String service;

  static const col = 'consignesReleve';

  void _transmettre(BuildContext ctx) {
    final ctl = ControleurFormulaire([
      const ChampDef(nom: 'equipe', libelle: 'Équipe suivante', requis: true, indicatif: 'l’équipe qui prend la relève'),
      const ChampDef(nom: 'texte', libelle: 'Consigne', type: TypeChamp.textarea, lignes: 3, requis: true, col: ColChamp.plein),
    ]);
    afficherModale<void>(ctx,
        titre: 'Transmettre une consigne de relève',
        sousTitre: service.isEmpty ? 'Tous services' : service,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('releve:enregistrer'),
                  libelle: 'Transmettre',
                  icone: LucideIcons.send,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final r = hosConsigneReleve(texte: '${v['texte'] ?? ''}', service: service, equipe: '${v['equipe'] ?? ''}', agent: acteur(c).nom, maintenant: c.aujourdhui);
                    if (r.refus != null) {
                      ToastsSigh.afficher(ctx, r.refus!.motif, type: TypeToast.erreur, detail: '${r.refus!.geste} (${r.refus!.code})');
                      return;
                    }
                    final ins = c.magasin.collection(col).inserer({'statut': 'actif', ...r.consigne!}, prefixe: 'REL');
                    fermer();
                    ToastsSigh.afficher(ctx, 'Consigne transmise à l’équipe ${v['equipe']}.', type: TypeToast.succes, annuler: ins.annuler);
                  }),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final jour = iso(c.aujourdhui);
    return ListenableBuilder(
        listenable: c.magasin.collection(col),
        builder: (ctx, _) {
          final consignes = [
            for (final x in c.magasin.collection(col).actives)
              if ((service.isEmpty || '${x['service']}' == service) && (x['jour'] == jour || x['acquittee'] != true)) x
          ]..sort((a, b) => '${b['le']}'.compareTo('${a['le']}'));
          return CarteSigh(
              titre: 'Relève des consignes',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (consignes.isEmpty) const Text('Aucune consigne transmise pour ce service aujourd’hui.'),
                for (final x in consignes)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        Expanded(
                            child: NoteSigh('${x['equipe']} — ${x['texte']} (par ${x['par']}${x['acquittee'] == true ? ', lue par ${x['acquitteePar']}' : ''})',
                                ton: x['acquittee'] == true ? TonSigh.neutre : TonSigh.attention, icone: LucideIcons.messageSquare)),
                        if (c.droit.editer && x['acquittee'] != true)
                          BoutonIcone(
                              key: Key('releve:acquitter:${x['id']}'),
                              icone: LucideIcons.check,
                              libelle: 'Acquitter (lue par l’équipe suivante)',
                              onPressed: () {
                                final r = hosAcquitterConsigne(x, agent: acteur(c).nom, maintenant: c.aujourdhui);
                                if (r.refus != null) {
                                  ToastsSigh.afficher(ctx, r.refus!.motif, type: TypeToast.erreur, detail: '${r.refus!.geste} (${r.refus!.code})');
                                  return;
                                }
                                final annuler = c.magasin.collection(col).mettreAJour(x['id'], r.patch!);
                                ToastsSigh.afficher(ctx, 'Consigne acquittée.', type: TypeToast.succes, annuler: annuler);
                              }),
                      ])),
                if (c.droit.editer)
                  Align(
                      alignment: Alignment.centerLeft,
                      child: BoutonSigh(
                          key: const Key('releve:transmettre'),
                          libelle: 'Transmettre une consigne de relève',
                          icone: LucideIcons.send,
                          variante: VarianteBouton.secondaire,
                          taille: TailleBouton.sm,
                          onPressed: () => _transmettre(ctx))),
              ]));
        });
  }
}
