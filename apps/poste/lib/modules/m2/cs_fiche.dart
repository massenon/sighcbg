import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'ag_tarif.dart' show avecTarifAg, champTarifAg;
import 'cs_commun.dart';
import 'cs_dossiers.dart' show chaineParcours;

const _plein = ColChamp.plein;

/// L'éditeur de lignes de médicaments (`editeurMedicaments`) : produit, quantité, posologie, durée — une carte par ligne.
class EditeurMedicamentsCs extends StatefulWidget {
  const EditeurMedicamentsCs(
      {super.key, required this.magasin, required this.peutEditer, this.alChangement, this.avecLigneLibre = false});
  final Magasin magasin;
  final bool peutEditer;
  final VoidCallback? alChangement;

  /// LA LIGNE LIBRE (Direction, 08/12/2026) : la liste « Médicament » propose aussi « Ligne libre », un médicament saisi en texte que le patient se procure lui-même
  /// (à sa charge) ; il figure sur l'ordonnance imprimée, n'est ni facturé, ni envoyé en caisse, ni déstocké. Proposée par « Nouvelle ordonnance ».
  final bool avecLigneLibre;

  @override
  State<EditeurMedicamentsCs> createState() => EditeurMedicamentsCsState();
}

class EditeurMedicamentsCsState extends State<EditeurMedicamentsCs> {
  final List<ControleurFormulaire> _lignes = [];

  @override
  void initState() {
    super.initState();
    if (widget.peutEditer) _lignes.add(_creer());
  }

  @override
  void dispose() {
    for (final l in _lignes) {
      l.dispose();
    }
    super.dispose();
  }

  ControleurFormulaire _creer() {
    final f = ControleurFormulaire([
      ChampDef(
          nom: 'produitId',
          libelle: 'Médicament',
          type: TypeChamp.select,
          indicatif: '— Médicament —',
          col: ColChamp.demi,
          options: [
            if (widget.avecLigneLibre) const OptionChamp(valeurLigneLibreCs, 'Ligne libre (saisie libre, à la charge du patient)'),
            ...optionsMedicamentsCs(widget.magasin),
          ]),
      if (widget.avecLigneLibre) ...[
        const ChampDef(
            nom: 'nomLibre',
            libelle: 'Nom du médicament',
            indicatif: 'Nom du médicament',
            col: ColChamp.demi,
            condition: (controle: 'produitId', quand: [valeurLigneLibreCs])),
        const ChampDef(nom: 'forme', libelle: 'Forme (facultatif)', indicatif: 'ex. comprimé', col: ColChamp.tiers, condition: (controle: 'produitId', quand: [valeurLigneLibreCs])),
        const ChampDef(nom: 'dosage', libelle: 'Dosage (facultatif)', indicatif: 'ex. 500 mg', col: ColChamp.tiers, condition: (controle: 'produitId', quand: [valeurLigneLibreCs])),
      ],
      const ChampDef(nom: 'quantite', libelle: 'Quantité', type: TypeChamp.nombre, col: ColChamp.tiers),
      const ChampDef(
          nom: 'posologie',
          libelle: 'Posologie',
          indicatif: 'Posologie (ex. 1 cp × 3/j)',
          col: ColChamp.demi),
      const ChampDef(nom: 'duree', libelle: 'Durée', indicatif: 'Durée', col: ColChamp.tiers),
    ], {'quantite': '1'});
    f.addListener(() => widget.alChangement?.call());
    return f;
  }

  void ajouter() {
    setState(() => _lignes.add(_creer()));
    widget.alChangement?.call();
  }

  void _retirer(ControleurFormulaire f) {
    setState(() => _lignes.remove(f));
    f.dispose();
    widget.alChangement?.call();
  }

  /// Les LIGNES LIBRES saisies (« à la charge du patient ») : un nom au moins ; jamais dans [collecter], donc jamais facturées ni déstockées.
  List<Map<String, Object?>> collecterLibres() => [
        for (final l in _lignes)
          if (l['produitId'] == valeurLigneLibreCs && '${l['nomLibre'] ?? ''}'.trim().isNotEmpty)
            {
              'nom': '${l['nomLibre']}'.trim(),
              'forme': '${l['forme'] ?? ''}'.trim(),
              'dosage': '${l['dosage'] ?? ''}'.trim(),
              'quantite': '${l['quantite'] ?? ''}'.trim(),
              'posologie': '${l['posologie'] ?? ''}'.trim(),
              'duree': '${l['duree'] ?? ''}'.trim(),
            }
      ];

  /// Les lignes saisies : produit DU CATALOGUE choisi et quantité positive.
  List<Map<String, Object?>> collecter() => [
        for (final l in _lignes)
          if ('${l['produitId'] ?? ''}'.isNotEmpty &&
              l['produitId'] != valeurLigneLibreCs &&
              (num.tryParse('${l['quantite'] ?? ''}') ?? 0) > 0)
            {
              'produitId': l['produitId'],
              'quantite': num.parse('${l['quantite']}'),
              'posologie': '${l['posologie'] ?? ''}',
              'duree': '${l['duree'] ?? ''}',
            }
      ];

  @override
  Widget build(BuildContext context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          key: const Key('prescription-medicaments'),
          children: [
            const Text('Médicaments prescrits (pharmacie & stock)',
                style: TextStyle(
                    color: JetonsShell.slate600,
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            for (final l in _lignes)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: JetonsShell.slate200)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    FormulaireSigh(controleur: l),
                    // La ligne libre se DIT : à la charge du patient, ni facturée, ni délivrée par la pharmacie (en petit, Direction, 08/12/2026).
                    ListenableBuilder(
                        listenable: l,
                        builder: (_, __) => l['produitId'] == valeurLigneLibreCs
                            ? Text('${csMentionChargePatient[0].toUpperCase()}${csMentionChargePatient.substring(1)} : ni facturée, ni délivrée par la pharmacie.',
                                key: const Key('cs:ligne-libre-mention'), style: const TextStyle(color: JetonsShell.slate500, fontSize: 11))
                            : const SizedBox.shrink()),
                  ])),
                  BoutonIcone(
                      icone: LucideIcons.trash2,
                      libelle: 'Retirer la ligne',
                      onPressed: () => _retirer(l)),
                ]),
              ),
            // Une commande d'écriture : absente sans le droit d'écrire M2.
            if (widget.peutEditer)
              Align(
                  alignment: Alignment.centerLeft,
                  child: BoutonSigh(
                      libelle: 'Ajouter un médicament',
                      icone: LucideIcons.plus,
                      taille: TailleBouton.sm,
                      variante: VarianteBouton.secondaire,
                      onPressed: ajouter)),
            // L'aide « Catalogue de la pharmacie, au prix d'achat sans marge… » rejoint les rappels retirés de l'écran (Direction, 08/12/2026) : la règle demeure.
          ]);
}

/// La valeur de l'entrée « Ligne libre » de la liste « Médicament » (jamais un identifiant de produit).
const String valeurLigneLibreCs = '__ligne_libre__';

/// `m2-consultation-fiche` — « Fiche de consultation » : la synthèse du dossier enregistré (diagnostic, conduite à tenir) et la SEULE étape de
/// prescription — médicaments, analyses, imagerie médicale. Elle REFUSE sans dossier enregistré (`SANS_DOSSIER`). Une ordonnance, UNE facture
/// globale à la caisse (part assureur / part patient) ; l'exécution — dispensation, prélèvement, imagerie — reste bloquée jusqu'au règlement.
class EcranFicheConsultation extends StatefulWidget with EcranMaquette {
  const EcranFicheConsultation({super.key});

  @override
  String get titre => 'Fiche de consultation';

  @override
  String get description =>
      'Synthèse du dossier de consultation : diagnostic, conduite à tenir, et SEULE étape de prescription — médicaments, analyses, imagerie médicale.';

  @override
  String get regle =>
      'La fiche récapitule un dossier de consultation enregistré et refuse sans lui. C’est uniquement ici que se prescrivent médicaments, analyses et imagerie : une ordonnance, une facture globale à la caisse (part assureur / part patient), et l’exécution — dispensation, prélèvement, imagerie — bloquée jusqu’au règlement.';

  @override
  State<EcranFicheConsultation> createState() => _EtatFiche();
}

class _EtatFiche extends State<EcranFicheConsultation> {
  bool _pret = false;
  Fiche? _dossierVise;
  Fiche? _dossierCourant;
  String? _derniereOrdonnance;
  late ControleurFormulaire _entete, _synthese, _examens, _orientation;
  final _editeur = GlobalKey<EditeurMedicamentsCsState>();

  @override
  void dispose() {
    if (_pret) {
      for (final f in [_entete, _synthese, _examens, _orientation]) {
        f.dispose();
      }
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pret) return;
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final id = CsNav.ficheDossierId;
    CsNav.ficheDossierId = null;
    _dossierVise = id == null ? null : m.collection('dossiersConsultation').parId(id);
    final maintenant = c.aujourdhui;
    String local(DateTime d) =>
        '${iso(d)}T${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    _entete = ControleurFormulaire([
      const ChampDef.section('Patient et dossier de consultation'),
      ChampDef(
          nom: 'patientCode',
          libelle: 'Dossier patient',
          type: TypeChamp.select,
          requis: true,
          col: _plein,
          options: optionsPatientsCs(m)),
      ChampDef(
          nom: 'medecin',
          libelle: 'Praticien',
          type: TypeChamp.select,
          requis: true,
          options: optionsPraticiensCs(m)),
      const ChampDef(
          nom: 'date',
          libelle: 'Date et heure',
          type: TypeChamp.dateHeure,
          requis: true),
    ], {
      if (_dossierVise != null) 'patientCode': _dossierVise!['patientCode'],
      if (_dossierVise != null && vrai(_dossierVise!['soignant']))
        'medecin': _dossierVise!['soignant'],
      'date': local(maintenant),
    });
    _synthese = ControleurFormulaire([
      const ChampDef.section('Synthèse et diagnostic'),
      const ChampDef(
          nom: 'resumeSyndromique',
          libelle: 'Résumé syndromique',
          // Une note clinique rédigée : éditeur riche (audit du 25/11/2026), texte brut gardé sous `resumeSyndromique`.
          type: TypeChamp.texteRiche,
          stockageTexte: true,
          lignes: 2,
          col: _plein),
      const ChampDef(
          nom: 'hypotheses',
          libelle: 'Hypothèses diagnostiques',
          type: TypeChamp.texteRiche, stockageTexte: true,
          lignes: 2,
          col: _plein),
      ChampDef(
          nom: 'pathologies',
          libelle: 'Pathologie(s) retenue(s)',
          type: TypeChamp.multiselect,
          // DIAGNOSTIC CIM-10 (Direction, 06/12/2026) : le référentiel se remplit par l'import d'un fichier (« Pathologies & morbidité ») ; tant qu'il est vide, le code et
          // le libellé se SAISISSENT ci-dessous (aucune nomenclature n'est fabriquée par le logiciel).
          requis: optionsPathologiesCs(m).isNotEmpty,
          col: _plein,
          options: optionsPathologiesCs(m),
          aide: optionsPathologiesCs(m).isEmpty
              ? 'Le référentiel des pathologies est vide : l’importer depuis « Pathologies & morbidité » (fichier CSV ou Excel). En attendant, saisir le code CIM-10 et le libellé ci-dessous.'
              : 'Référentiel de morbidité de la clinique. La première citée est retenue comme principale.'),
      ChampDef(
          nom: 'diagnosticCode',
          libelle: 'Code CIM-10 saisi (hors référentiel)',
          requisSi: (v) => optionsPathologiesCs(m).isEmpty,
          aide: 'Seulement si le code n’est pas au référentiel : il compte à la morbidité comme « hors référentiel », à rapprocher après l’import.'),
      const ChampDef(nom: 'diagnosticLibelle', libelle: 'Libellé CIM-10 saisi'),
      const ChampDef(
          nom: 'diagnostic',
          libelle: 'Diagnostic retenu',
          type: TypeChamp.textarea,
          lignes: 2,
          requis: true,
          col: _plein,
          aide: 'La phrase clinique — la pathologie ci-dessus sert au comptage.'),
      const ChampDef(
          nom: 'traitementEmblee',
          libelle: 'Traitement d’emblée',
          type: TypeChamp.texteRiche, stockageTexte: true,
          lignes: 2,
          col: _plein,
          aide: 'Si nécessaire avant les résultats.'),
      const ChampDef(
          nom: 'conduite',
          libelle: 'Conduite à tenir',
          // Une note clinique rédigée : éditeur riche (audit du 25/11/2026), texte brut gardé sous `conduite`.
          type: TypeChamp.texteRiche,
          stockageTexte: true,
          lignes: 2,
          col: _plein),
    ]);
    _examens = ControleurFormulaire([
      ChampDef(
          nom: 'analyses',
          libelle: 'Analyses de laboratoire prescrites',
          type: TypeChamp.multiselect,
          col: _plein,
          options: optionsAnalysesCs(m),
          aide: 'Chaque analyse engendre sa demande au laboratoire, bloquée jusqu’au règlement.'),
      ChampDef(
          nom: 'imagerie',
          libelle: 'Imagerie médicale prescrite',
          type: TypeChamp.multiselect,
          col: _plein,
          options: optionsImagerieCs(m),
          aide: 'Échographie, radiographie, mammographie, scanner, IRM — la demande part au poste d’imagerie, exécutable après la caisse.'),
    ]);
    _orientation = ControleurFormulaire([
      const ChampDef.section('Orientation et décision médicale'),
      ChampDef(
          nom: 'orientation',
          libelle: 'Orientation',
          type: TypeChamp.select,
          requis: true,
          options: [for (final o in csOrientations) OptionChamp(o.valeur, o.libelle)]),
      const ChampDef(
          nom: 'prochainRdv',
          libelle: 'Prochain rendez-vous (retour à domicile)',
          type: TypeChamp.dateHeure,
          aide: 'Posé à l’agenda comme un contrôle planifié.'),
      // Le tarif se CHOISIT au référentiel (types de consultation : jour, garde-nuit, férié… tels que « Tarifs de consultation » les porte) ; plus de 3 000 proposé d'office.
      champTarifAg(c, libelle: 'Tarif de la consultation (FCFA)'),
    ]);
    _pret = true;
  }

  Fiche? _patient(ContexteEcran c) {
    final code = '${_entete['patientCode'] ?? ''}';
    if (code.isEmpty) return null;
    return c.magasin.collection('patients').actives.where((p) => p['code'] == code).firstOrNull;
  }

  /// Le dossier sur lequel la fiche s'appuie : le dossier visé s'il appartient au patient, sinon le plus récent des dossiers enregistrés.
  Fiche? _dossierDe(ContexteEcran c, Fiche? p) {
    if (p == null) return null;
    final s = stockDe(c);
    var d = (_dossierVise != null &&
            _dossierVise!['patientCode'] == p['code'] &&
            csDossierEnregistre(_dossierVise))
        ? _dossierVise
        : csDossierActifDe(s, p['code']);
    if (d != null) d = c.magasin.collection('dossiersConsultation').parId(d['id']);
    return d;
  }

  String _total(ContexteEcran c, Fiche? p) {
    final m = c.magasin;
    final s = stockDe(c);
    final assure = p != null &&
        carteValide(p, m.collection('couverturesAssurance').toutes, c.aujourdhui.toIso8601String());
    double mMed = 0, mAna = 0, mImg = 0;
    // Un médicament SANS prix d'achat se prescrit (Direction, 16/11/2026) mais ne compte pour RIEN dans l'estimation (jamais pour 0) : il est NOMMÉ « prix à valoriser ».
    final aValoriser = <String>[];
    for (final l in _editeur.currentState?.collecter() ?? const <Map<String, Object?>>[]) {
      final pr = m.collection('produits').parId(l['produitId']);
      if (pr != null && nombreOuZero(pr['prixAchat']) <= 0) aValoriser.add('${pr['designation'] ?? pr['code']}');
      mMed += nombreOuZero(pr?['prixAchat']) * nombreOuZero(l['quantite']);
    }
    final sansTarif = <String>[];
    for (final code in (_examens['analyses'] as List? ?? const [])) {
      final p = TarifsPoste.prixAnalyse(m, code, aujourdhui: c.aujourdhui, assure: assure);
      if (p == null || p <= 0) sansTarif.add('$code');
      mAna += nombreOuZero(p);
    }
    final examens = m.collection('examensImagerie').actives;
    for (final code in (_examens['imagerie'] as List? ?? const [])) {
      final ex = examens.where((x) => x['code'] == code).firstOrNull;
      final pr = csTarifPrix(s, vrai(ex?['tarifCode']) ? ex!['tarifCode'] : code, assure, date: c.aujourdhui);
      if (pr.montant == null) sansTarif.add('${ex?['label'] ?? code}');
      mImg += nombreOuZero(pr.montant);
    }
    return '${money(mMed + mAna + mImg)}  (médicaments ${money(mMed, avecDevise: false)} · analyses ${money(mAna, avecDevise: false)} · imagerie ${money(mImg, avecDevise: false)})${sansTarif.isNotEmpty ? ' — prix à définir : ${sansTarif.join(', ')}' : ''}${aValoriser.isEmpty ? '' : ' — prix à valoriser (prescrit, réglé quand le prix d’achat sera fixé) : ${aValoriser.join(', ')}'}';
  }

  Fiche? _exigerOrdonnance(ContexteEcran c, String quoi) {
    final ord = _derniereOrdonnance == null
        ? null
        : c.magasin.collection('ordonnances').parId(_derniereOrdonnance);
    if (ord != null) return ord;
    ToastsSigh.afficher(context, 'Aucune ordonnance à imprimer.',
        type: TypeToast.erreur,
        detail:
            'Cliquer d’abord sur « Enregistrer et prescrire » : $quoi reprend ce qui a réellement été transmis, et non le contenu du formulaire.');
    return null;
  }

  void _enregistrer(ContexteEcran c) {
    final a = _entete.valider(),
        b = _synthese.valider(),
        o = _orientation.valider(),
        x = _examens.valider();
    if (a == null || b == null || o == null || x == null) {
      ToastsSigh.afficher(context, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
      return;
    }
    if (DateTime.tryParse('${a['date']}'.replaceFirst(' ', 'T')) == null) {
      ToastsSigh.afficher(context, 'Date et heure invalides : saisir AAAA-MM-JJThh:mm.',
          type: TypeToast.erreur);
      return;
    }
    // Aucun type choisi : 0, pas le défaut du moteur (la règle de la maquette, figée par ses vecteurs, met 3 000 à un tarif vide) — la consultation n'est pas facturée
    // tant qu'un type du référentiel n'est pas choisi ; aucun prix n'est proposé d'office.
    final tarif = avecTarifAg(c, {...o, 'date': a['date']})['tarif'] ?? 0;
    final ResultatFiche res;
    try {
      res = csEnregistrerFiche(
          stockDe(c),
          {
            ...a, ...b, ...o, ...x,
            'date': '${a['date']}'.replaceFirst(' ', 'T'),
            'prochainRdv': '${o['prochainRdv'] ?? ''}'.isEmpty ? null : '${o['prochainRdv']}'.replaceFirst(' ', 'T'),
            'tarif': tarif,
            'dossierConsultationId': _dossierCourant?['id'],
            'medicaments': _editeur.currentState?.collecter() ?? const [],
            // LA LIGNE LIBRE à la fiche (Direction, 08/12/2026) : imprimée sur l'ordonnance, jamais facturée, déstockée ni envoyée à la pharmacie (`csLignesLibres`).
            'lignesLibres': csLignesLibres(_editeur.currentState?.collecterLibres() ?? const <Map<String, Object?>>[]),
          },
          sessionDe(c));
    } on RefusCs catch (e) {
      ToastsSigh.afficher(
          context,
          e.code == 'SANS_DOSSIER' ? 'Fiche refusée : aucun dossier de consultation.' : 'Enregistrement refusé.',
          type: TypeToast.erreur,
          detail: e.message,
          duree: const Duration(seconds: 10));
      return;
    }
    final ord = res.prescription;
    _derniereOrdonnance = ord == null ? null : '${ord.ordonnance['id']}';
    _dossierVise = null;
    final envois = <String>[];
    // Une consultation SANS prescription mais tarifée : l'ordonnance ne porte que la ligne de consultation, la facture attend quand même à la caisse.
    final consultationSeule = ord != null &&
        ord.demandes.isEmpty &&
        ord.demandesImagerie.isEmpty &&
        ((ord.ordonnance['medicaments'] as List?) ?? const []).isEmpty;
    if (ord != null) {
      if (ord.demandes.isNotEmpty) envois.add('${ord.demandes.length} analyse(s) au laboratoire');
      if (ord.demandesImagerie.isNotEmpty) {
        envois.add('${ord.demandesImagerie.length} examen(s) à l’imagerie');
      }
      if (((ord.ordonnance['medicaments'] as List?) ?? const []).isNotEmpty) {
        envois.add('pharmacie informée');
      }
      final libres = ((ord.ordonnance['medicamentsLibres'] as List?) ?? const []).length;
      if (libres > 0) envois.add('$libres ligne(s) libre(s) $csMentionChargePatient, ni facturée(s) ni délivrée(s)');
      // Une ordonnance de lignes libres seules n'a pas de facture : rien n'attend à la caisse.
      if (ord.facture['numero'] != null) envois.add('facture ${ord.facture['numero']} en attente à la caisse');
    }
    final sansFacture = ord != null && ord.facture['numero'] == null;
    setState(() {});
    ToastsSigh.afficher(context,
        'Fiche de consultation enregistrée — dossier ${csEtatDossier(res.dossier['etat'])['label']}.',
        type: TypeToast.succes,
        duree: const Duration(seconds: 9),
        // Décision du 06/12/2026 (soir) : sans tarif configuré, la consultation n'est pas facturée et l'écran le DIT (jamais 3 000 par défaut).
        detail: [
          envois.isEmpty ? 'Aucune prescription.' : envois.join(' · '),
          if (nombreOuZero(tarif) <= 0) 'Tarif de consultation non configuré : la consultation n’est pas facturée (choisir le type de consultation au référentiel des tarifs).',
        ].join(' '));
    final ecran = context;
    afficherModale<void>(ecran,
        titre: 'Consultation enregistrée',
        sousTitre: consultationSeule && !sansFacture
            ? 'Facture ${ord.facture['numero']} — consultation seule'
            : ord != null
                ? (sansFacture ? 'Ordonnance ${ord.ordonnance['numero']} — sans facture' : 'Ordonnance ${ord.ordonnance['numero']} — facture ${ord.facture['numero']}')
                : '${res.consultation['patient']}',
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (consultationSeule && !sansFacture)
            const NoteSigh(
                'Aucune prescription : seule la consultation est facturée. La facture attend à la caisse.',
                icone: LucideIcons.coins)
          else if (sansFacture)
            const NoteSigh('Lignes libres seules, $csMentionChargePatient : l’ordonnance s’imprime ; rien ne part à la caisse ni à la pharmacie.',
                ton: TonSigh.neutre, icone: LucideIcons.info)
          else if (ord != null)
            const NoteSigh(
                'Une facture globale attend à la caisse. La dispensation, le prélèvement et l’imagerie restent bloqués jusqu’au règlement.',
                icone: LucideIcons.coins)
          else
            const NoteSigh('Aucune prescription : rien ne part à la caisse.',
                ton: TonSigh.neutre, icone: LucideIcons.info),
          if (ord != null && !sansFacture) ...[
            const SizedBox(height: 12),
            DescListeSigh([
              ('Médicaments', nombre(((ord.ordonnance['medicaments'] as List?) ?? const []).length)),
              ('Analyses', nombre(ord.demandes.length)),
              ('Imagerie médicale', nombre(ord.demandesImagerie.length)),
              (
                'À régler à la caisse',
                money(ord.facture['partPatient'] ?? ord.facture['montantTTC'])
              ),
              ('Part assureur', money(ord.facture['partAssurance'] ?? 0)),
              ('Dossier', '${res.dossier['reference']} — ${csEtatDossier(res.dossier['etat'])['label']}'),
            ]),
          ],
          if (res.suites.isNotEmpty) ...[
            const SizedBox(height: 12),
            NoteSigh('Orientation : ${csLibelleOrientation(res.consultation['orientation'])}.',
                ton: TonSigh.attention, icone: LucideIcons.route),
          ],
        ]),
        pied: (fermer) => [
              BoutonSigh(
                  libelle: 'Fermer',
                  variante: VarianteBouton.secondaire,
                  onPressed: fermer),
              if (ord != null &&
                  (((ord.ordonnance['medicaments'] as List?) ?? const []).isNotEmpty || ((ord.ordonnance['medicamentsLibres'] as List?) ?? const []).isNotEmpty))
                BoutonSigh(
                    libelle: 'Ordonnance',
                    icone: LucideIcons.fileText,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => imprimerOrdonnance(
                        ecran, c.magasin.collection('ordonnances').parId(ord.ordonnance['id'])!)),
              if (ord != null && ord.demandes.isNotEmpty)
                BoutonSigh(
                    libelle: 'Bulletin d’analyses',
                    icone: LucideIcons.flaskConical,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => imprimerBulletin(
                        ecran, c.magasin.collection('ordonnances').parId(ord.ordonnance['id'])!)),
              for (final s in res.suites)
                BoutonSigh(
                    libelle: s.label,
                    icone: LucideIcons.arrowRight,
                    onPressed: () {
                      fermer();
                      c.aller(s.ecran);
                    }),
            ]);
  }

  @override
  Widget build(BuildContext context) => GardeSensible(categorie: 'notes_consultation', enfant: Builder(builder: _corps));

  /// LE BANDEAU D'ALLERGIE (Direction, 06/12/2026) : permanent en tête de la fiche ; il dit aussi les dernières constantes et ce qu'elles ont d'anormal.
  Widget _bandeauAllergie(ContexteEcran c, Fiche p) {
    final acces = AccesSensible.de(c);
    final b = patBandeau(p);
    final releve = csDernierReleve(stockDe(c), p['code'], p['id']);
    final reglage = reglageTexteA(c.magasin.collection(parCollectionParametres).toutes, cleBornesVitales, iso(c.aujourdhui));
    // Deux niveaux, selon le sexe et l'âge du patient (08/12/2026).
    final anomalies = releve == null ? const <String>[] : patAnomaliesReleve(releve, reglage, patient: p);
    final morceaux = [
      acces.peut('allergies_traitements') ? (b.allergies.isEmpty ? 'Aucune allergie connue' : 'ALLERGIES : ${b.allergies.join(', ')}') : 'Allergies : information réservée',
      if (acces.peut('groupe_serologies')) 'Groupe ${b.groupeSanguin ?? 'non renseigné'}',
      if (acces.peut('antecedents') && b.chroniques.isNotEmpty) 'Chronique(s) : ${b.chroniques.join(', ')}',
      if (anomalies.isNotEmpty) 'Constantes hors bornes : ${anomalies.join(', ')}',
    ];
    final alerte = acces.peut('allergies_traitements') && b.allergies.isNotEmpty || anomalies.isNotEmpty;
    return NoteSigh(morceaux.join('  ·  '),
        key: const Key('cs:bandeau-allergie'), ton: alerte ? TonSigh.danger : TonSigh.neutre, icone: LucideIcons.triangleAlert);
  }

  /// L'ONGLET « SOINS » de la fiche (Direction, 06/12/2026) : les prescriptions de soins du patient, leur paiement (`csStatutPaiementSoin`) et les administrations
  /// exécutées (heure, exécutant). Prescrire des soins se fait au registre des prescriptions (même moteur, `csPrescrireSoins`).
  Widget _soinsDuPatient(ContexteEcran c, Fiche p) {
    bool duPatient(Fiche x) => x['patientCode'] == p['code'] || (vrai(p['id']) && x['patientId'] == p['id']);
    final soins = trierPar([for (final x in c.magasin.collection('prescriptions').actives) if (x['type'] == 'soins' && duPatient(x)) x], (x) => x['date'], descendant: true);
    final faits = trierPar([for (final x in c.magasin.collection('administrations').actives) if (duPatient(x)) x], (x) => x['dateHeure'], descendant: true);
    final factures = c.magasin.collection('factures').actives;
    return CarteSigh(
        key: const Key('cs:soins'),
        titre: 'Soins infirmiers',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (c.droit.editer)
            Align(
                alignment: Alignment.centerLeft,
                child: BoutonSigh(
                    libelle: 'Prescrire des soins',
                    icone: LucideIcons.handHeart,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => c.aller('m2-prescriptions'))),
          const SizedBox(height: 8),
          soins.isEmpty
              ? const VideSigh('Aucune prescription de soins pour ce patient.', icone: LucideIcons.handHeart)
              : MiniTableauSigh(colonnes: [
                  ColonneMini('Prescription', (x) => '${x['reference'] ?? ''}'),
                  ColonneMini('Actes', (x) => [for (final l in (x['lignes'] as List? ?? const [])) if (l is Map) '${l['libelle']}'].join(', ')),
                  ColonneMini('Paiement', (x) => csStatutPaiementSoinLu(csStatutPaiementSoin(x, factures: factures)).libelle),
                  ColonneMini('État', (x) => x['statut'] == 'termine' ? 'Terminée' : 'En cours'),
                ], lignes: soins.take(8).toList()),
          if (faits.isNotEmpty) ...[
            const SizedBox(height: 8),
            MiniTableauSigh(colonnes: [
              ColonneMini('Exécuté le', (x) => texteDateHeureCs(x['dateHeure'])),
              ColonneMini('Soin', (x) => '${x['libelle'] ?? ''}'),
              ColonneMini('Exécutant', (x) => '${x['executant'] ?? '—'}'),
            ], lignes: faits.take(8).toList()),
          ],
        ]));
  }

  /// Les suites de la consultation depuis la fiche (certificat ou arrêt de travail, hospitalisation, compte rendu PDF) et l'historique des consultations du patient.
  Widget _suitesEtHistorique(BuildContext context, ContexteEcran c, Fiche p) {
    final anciennes = trierPar([
      for (final x in c.magasin.collection('consultations').actives)
        if (x['patientCode'] == p['code'] || x['patientId'] == p['id']) x
    ], (x) => x['date'], descendant: true);
    return CarteSigh(
        titre: 'Suites et historique du patient',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            BoutonSigh(
                key: const Key('cs:certificat'),
                libelle: 'Certificat / arrêt de travail',
                icone: LucideIcons.fileBadge,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () => c.aller('m1-pieces')),
            BoutonSigh(
                key: const Key('cs:hospitalisation'),
                libelle: 'Proposer une hospitalisation',
                icone: LucideIcons.bedDouble,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () => c.aller('m3-admissions')),
            if (_dossierCourant != null)
              BoutonSigh(
                  key: const Key('cs:compte-rendu'),
                  libelle: 'Compte rendu (PDF)',
                  icone: LucideIcons.fileText,
                  taille: TailleBouton.sm,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => imprimerRapportMedicalConsultation(context, _dossierCourant!)),
          ]),
          const SizedBox(height: 8),
          const NoteSigh('L’orientation « hospitalisation » de la fiche notifie l’admission ; le certificat se délivre au registre « Certificats & attestations », qui reprend le patient.',
              ton: TonSigh.neutre, icone: LucideIcons.info),
          const SizedBox(height: 12),
          anciennes.isEmpty
              ? const VideSigh('Aucune consultation antérieure.', icone: LucideIcons.history)
              : MiniTableauSigh(colonnes: [
                  ColonneMini('Date', (x) => dateFR(DateTime.tryParse('${x['date']}') ?? c.aujourdhui)),
                  ColonneMini('Diagnostic', (x) => [if (vrai(x['diagnosticCode'])) '${x['diagnosticCode']}', if (vrai(x['diagnostic'])) '${x['diagnostic']}'].join(' — ')),
                  ColonneMini('Médecin', (x) => '${x['medecin'] ?? ''}'),
                ], lignes: anciennes.take(8).toList()),
        ]));
  }

  Widget _corps(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([
          _entete,
          _synthese,
          _examens,
          _orientation,
          m.collection('dossiersConsultation'),
        ]),
        builder: (ctx, _) {
          final p = _patient(c);
          _dossierCourant = _dossierDe(c, p);
          final releve = p == null ? null : csDernierReleve(stockDe(c), p['code'], p['id']);
          final recap = p == null
              ? const SizedBox()
              : (_dossierCourant == null
                  ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const NoteSigh(
                          'Fiche impossible sans dossier. $csMessageSansDossier',
                          ton: TonSigh.danger,
                          icone: LucideIcons.folderX),
                      const SizedBox(height: 12),
                      Align(
                          alignment: Alignment.centerLeft,
                          child: BoutonSigh(
                              libelle: 'Ouvrir les dossiers de consultation',
                              icone: LucideIcons.folderHeart,
                              onPressed: () => c.aller('m2-dossiers-consultation'))),
                      const SizedBox(height: 12),
                      SectionSigh(
                          titre: 'Zone 1 — constantes de l’accueil',
                          child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: blocConstantes(releve == null
                                  ? null
                                  : (valeurs: csCopieReleve(releve)!, source: 'accueil')))),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      NoteSigh(
                          'Récapitulatif du dossier ${_dossierCourant!['reference'] ?? _dossierCourant!['id']} — ${csEtatDossier(_dossierCourant!['etat'])['label']}. Pour corriger l’anamnèse ou l’examen, revenir au dossier : la fiche le lit, elle ne le réécrit pas.',
                          ton: TonSigh.succes,
                          icone: LucideIcons.folderCheck),
                      const SizedBox(height: 12),
                      recapDossier(m, _dossierCourant!, releve: releve),
                    ]));
          final principal = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (p != null) ...[_bandeauAllergie(c, p), const SizedBox(height: 16)],
            CarteSigh(
                titre: 'Dossier de consultation — récapitulatif',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  FormulaireSigh(controleur: _entete),
                  const SizedBox(height: 16),
                  recap,
                ])),
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Synthèse, diagnostic et conduite à tenir',
                child: FormulaireSigh(controleur: _synthese)),
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Prescription — la seule étape où l’on prescrit',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  EditeurMedicamentsCs(
                      key: _editeur,
                      magasin: m,
                      peutEditer: c.droit.editer,
                      // La « ligne libre » (Direction, 08/12/2026 au soir) : comme à « Nouvelle ordonnance », à la charge du patient, jamais facturée ni déstockée.
                      avecLigneLibre: true,
                      alChangement: () {
                        if (mounted) setState(() {});
                      }),
                  const SizedBox(height: 16),
                  FormulaireSigh(controleur: _examens),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                        color: JetonsShell.slate50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: JetonsShell.slate200)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text(
                          'Total de la prescription (avant répartition assureur / patient)',
                          style: TextStyle(color: JetonsShell.slate500, fontSize: 12)),
                      Text(_total(c, p),
                          style: const TextStyle(
                              color: JetonsShell.slate800,
                              fontSize: 14,
                              fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ])),
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Orientation',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  FormulaireSigh(controleur: _orientation),
                  const SizedBox(height: 16),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    // Une commande d'écriture : absente sans le droit d'écrire M2 (aide-soignante, surveillant, technicien d'échographie).
                    if (c.droit.editer)
                      BoutonSigh(
                          libelle: 'Enregistrer et prescrire',
                          icone: LucideIcons.save,
                          onPressed: () => _enregistrer(c)),
                    BoutonSigh(
                        libelle: 'Éditer l’ordonnance',
                        icone: LucideIcons.fileText,
                        variante: VarianteBouton.secondaire,
                        onPressed: () {
                          final o = _exigerOrdonnance(c, 'l’ordonnance');
                          if (o != null) imprimerOrdonnance(context, o);
                        }),
                    BoutonSigh(
                        libelle: 'Éditer le bulletin d’analyses',
                        icone: LucideIcons.flaskConical,
                        variante: VarianteBouton.secondaire,
                        onPressed: () {
                          final o = _exigerOrdonnance(c, 'le bulletin');
                          if (o != null) imprimerBulletin(context, o);
                        }),
                  ]),
                ])),
          ]);
          final aside = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (p != null) ...[_suitesEtHistorique(context, c, p), const SizedBox(height: 16), _soinsDuPatient(c, p), const SizedBox(height: 16)],
            CarteSigh(titre: 'Enchaînement du parcours', child: chaineParcours(const [
              ('Accueil — Zone 1', 'Identité, couverture, constantes saisies et verrouillées', 'Étape 1', TonSigh.succes),
              ('Dossier de consultation', 'Anamnèse, antécédents, examen IPPOA — enregistré d’abord', 'Étape 2', TonSigh.succes),
              ('Fiche de consultation', 'Synthèse, diagnostic, conduite à tenir', 'Étape 3', TonSigh.navy),
              ('Prescription', 'Médicaments (M6), analyses (M5), imagerie (M2) — ici seulement', 'Étape 4', TonSigh.info),
              ('Caisse', 'Facture globale, part assureur / patient ; l’aval se débloque au règlement (M8)', 'Étape 5', TonSigh.attention),
            ])),
            // La carte « Rappels de facturation » n'est plus affichée (Direction, 08/12/2026) : les règles demeurent.
          ]);
          return LayoutBuilder(builder: (_, w) {
            if (w.maxWidth >= 1024) {
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 2, child: principal),
                const SizedBox(width: 16),
                Expanded(child: aside),
              ]);
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              principal,
              const SizedBox(height: 16),
              aside,
            ]);
          });
        });
  }
}
