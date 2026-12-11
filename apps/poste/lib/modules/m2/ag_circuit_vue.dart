import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_parametres.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m8/facture_sortie_vue.dart' show blocFactureFinPriseEnCharge;
import 'ag_commun.dart';
import 'cs_modale.dart';
import 'praticiens_commun.dart';

/// LE CIRCUIT DU PATIENT EN CONSULTATION, CÔTÉ ÉCRAN (Direction, 06/12/2026). Les règles sont dans `packages/domaine/lib/src/consultation/ag_circuit.dart` ; ici, les gestes :
/// « Enregistrer l'arrivée » / « Envoyer aux constantes » (agenda, rendez-vous), l'étape dans la file, l'appel (refusé tant que les constantes manquent), la réaffectation à un
/// autre médecin, le statut de facturation et « Envoyer en caisse » (le circuit de facturation EXISTANT de la fin de prise en charge, jamais un second).

/// La clé du réglage « ticket nominatif à l'écran d'appel ». Tant que le registre des paramètres ne le déclare pas, l'écran reste ANONYME (un numéro, jamais un nom).
const cleAppelNominatif = 'accueil.appelNominatif';

/// L'écran d'appel affiche-t-il le nom à côté du numéro ? Le réglage de la clinique en vigueur aujourd'hui ; anonyme à défaut (réglage absent, illisible ou « non »).
bool appelNominatifAg(ContexteEcran c) {
  if (definitionDeParametre(cleAppelNominatif) == null) return false;
  try {
    return serviceParametres(c.magasin, auteur: () => 'lecture').valeur(cleAppelNominatif, parametreDateIso(c.aujourdhui)) == true;
  } catch (_) {
    return false;
  }
}

/// L'étape d'un ticket, lue avec les relevés de constantes et les consultations du magasin.
String? etapeTicketAg(ContexteEcran c, Fiche t) =>
    agEtapeDe(t, constantes: c.magasin.collection('constantes').actives, consultations: c.magasin.collection('consultations').actives);

/// L'ALERTE D'ANOMALIE VITALE d'un ticket (Direction, 06/12/2026) : les constantes hors bornes du relevé pris depuis l'arrivée, visibles dans la file du médecin. Les bornes
/// sont celles de la règle existante des constantes (`patAnormale`, la feuille de température de la clinique) : aucune n'est écrite ici. Vide : rien à signaler, ou pas de relevé.
List<String> alerteVitaleAg(ContexteEcran c, Fiche t) {
  final r = agConstantesDepuisArrivee(t, c.magasin.collection('constantes').actives);
  // Direction, 06/12/2026 : s'y ajoutent les bornes RÉGLÉES de la tension, de la glycémie et de la douleur (`constantes.bornesVitales` : valeurs proposées semées le 08/12/2026, à valider par le médecin chef).
  if (r == null) return const [];
  // 08/12/2026 : deux niveaux, selon le sexe et l'âge du patient du relevé.
  final patient = c.magasin.collection('patients').actives.where((p) => p['id'] == r['patientId'] || (r['patientCode'] != null && p['code'] == r['patientCode'])).firstOrNull;
  return patAnomaliesReleve(r, reglageTexteA(c.magasin.collection(parCollectionParametres).toutes, cleBornesVitales, iso(c.aujourdhui)), patient: patient);
}

/// La pastille de l'alerte vitale ; rien quand tout est dans les bornes.
Widget badgeAlerteVitaleAg(List<String> anomalies) =>
    anomalies.isEmpty ? const SizedBox.shrink() : BadgeSigh('Constantes hors bornes : ${anomalies.join(', ')}', key: const Key('ag:alerte-vitale'), ton: TonSigh.danger);

/// La pastille de l'étape ; rien pour un ticket hors circuit.
Widget badgeEtapeAg(String? etape) {
  final e = agEtapeParCode(etape);
  return e == null ? const SizedBox.shrink() : BadgeSigh(e.libelle, ton: tonAg(e.ton));
}

/// Le ticket actif (non archivé) d'un rendez-vous, s'il est entré en file.
Fiche? ticketDuRendezVousAg(ContexteEcran c, Fiche rdv) =>
    c.magasin.collection('fileAttente').actives.where((t) => t['rdvId'] == rdv['id'] && agVrai(rdv['id'])).firstOrNull;

void _refus(BuildContext ecran, RefusAg r) => ToastsSigh.afficher(ecran, r.motif, type: TypeToast.erreur, detail: '${r.geste} (${r.code})');

/// « Enregistrer l'arrivée » : le patient entre en file de consultation, EN ATTENTE DES CONSTANTES ; le rendez-vous passe en cours, à l'heure d'arrivée. Annulable d'un geste.
void enregistrerArriveeAg(BuildContext ecran, Fiche rdv) {
  final c = ContexteEcran.of(ecran);
  final file = c.magasin.collection('fileAttente');
  final Fiche t;
  try {
    t = agTicketArrivee(rdv: rdv, patients: patientsAg(c), tous: file.toutes, maintenant: c.aujourdhui);
  } on RefusAg catch (r) {
    _refus(ecran, r);
    return;
  }
  final ins = file.inserer(t, prefixe: 'FIL');
  final dejaEnCours = rdv['statut'] == 'en_cours';
  final maj = dejaEnCours ? null : c.magasin.collection('consultations').mettreAJour(rdv['id'], agPatchArriveeRdv(c.aujourdhui));
  ToastsSigh.afficher(ecran, 'Arrivée enregistrée — numéro ${t['numero']}.',
      type: TypeToast.succes,
      detail: '${t['patient']} — ${agEtapeParCode(agEtapeConstantes)!.libelle}',
      messageAnnulation: 'Arrivée annulée.',
      annuler: () {
        ins.annuler();
        maj?.call();
      });
}

/// Les gestes du circuit dans le détail d'un rendez-vous (agenda, « Rendez-vous & visites »). Une commande interdite ou sans objet est ABSENTE.
List<Widget> boutonsCircuitAg(BuildContext ecran, Fiche r) {
  final c = ContexteEcran.of(ecran);
  if (!c.droit.editer || agVrai(r['nonPatient'])) return const [];
  final ticket = ticketDuRendezVousAg(c, r);
  void fermerPuis(VoidCallback f) {
    Navigator.of(ecran, rootNavigator: true).pop();
    f();
  }

  final statut = r['statut'];
  final fact = agStatutFacturation(r, c.magasin.collection('factures').actives);
  return [
    if (ticket == null && (statut == 'planifiee' || statut == 'reporte'))
      BoutonSigh(
          key: const Key('ag:arrivee'),
          libelle: 'Enregistrer l’arrivée',
          icone: LucideIcons.logIn,
          taille: TailleBouton.sm,
          onPressed: () => fermerPuis(() => enregistrerArriveeAg(ecran, r))),
    if (ticket == null && statut == 'en_cours')
      BoutonSigh(
          key: const Key('ag:constantes'),
          libelle: 'Envoyer aux constantes',
          icone: LucideIcons.heartPulse,
          taille: TailleBouton.sm,
          variante: VarianteBouton.secondaire,
          onPressed: () => fermerPuis(() => enregistrerArriveeAg(ecran, r))),
    if (fact?.code == 'a_facturer')
      BoutonSigh(
          key: const Key('ag:caisse'),
          libelle: 'Envoyer en caisse',
          icone: LucideIcons.receipt,
          taille: TailleBouton.sm,
          variante: VarianteBouton.secondaire,
          onPressed: () => fermerPuis(() => envoyerEnCaisseAg(ecran, r))),
    if (ticket != null && peutCloturerTicketAg(c, ticket))
      BoutonSigh(
          key: const Key('ag:cloturer'),
          libelle: 'Clôturer le ticket',
          icone: LucideIcons.ticketCheck,
          taille: TailleBouton.sm,
          variante: VarianteBouton.secondaire,
          onPressed: () => fermerPuis(() => cloturerTicketAg(ecran, c, ticket))),
  ];
}

/// CLÔTURER LE TICKET (Direction, 06/12/2026) : la venue est finie (le patient part à la caisse) ; le ticket passe « clôturé », qui et quand restent écrits
/// (`agPatchCloture`). Un ticket hors circuit ou déjà clos n'offre pas la commande. Annulable d'un geste.
void cloturerTicketAg(BuildContext ecran, ContexteEcran c, Fiche ticket) {
  final annuler = c.magasin.collection('fileAttente').mettreAJour(ticket['id'], agPatchCloture(acteur(c).nom, c.aujourdhui));
  ToastsSigh.afficher(ecran, 'Ticket ${ticket['numero'] ?? ''} clôturé.', type: TypeToast.succes, annuler: annuler);
}

/// La commande « Clôturer le ticket » est-elle offerte ? Ticket du circuit, ni clos ni encore en attente des constantes.
bool peutCloturerTicketAg(ContexteEcran c, Fiche ticket) {
  final e = etapeTicketAg(c, ticket);
  return c.droit.editer && e != null && e != agEtapeClos && e != agEtapeConstantes;
}

/// « Envoyer en caisse » : la facture de fin de prise en charge de la consultation, par le moteur EXISTANT (ce qui a été réellement fait ce jour-là et pas encore facturé, au
/// prix du référentiel ; ses refus sont nommés). Aucun montant n'est saisi ici.
Future<void> envoyerEnCaisseAg(BuildContext ecran, Fiche r) {
  final c = ContexteEcran.of(ecran);
  return afficherModale<void>(ecran,
      titre: 'Envoyer en caisse — ${r['patient']}',
      sousTitre: 'La facture se compose de ce qui a été fait, au prix du référentiel tarifaire.',
      corps: Builder(
          builder: (modale) =>
              blocFactureFinPriseEnCharge(modale, c, type: hosFinConsultation, patientId: r['patientId'], jour: agDate(r['date'])?.toLocal())),
      pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
}

/// La ligne « Facturation » du détail : la pastille du statut, ou « — » tant que la personne n'est pas venue.
Widget badgeFacturationAg(ContexteEcran c, Fiche r) {
  final f = agStatutFacturation(r, c.magasin.collection('factures').actives);
  return f == null ? const Text('—') : BadgeSigh(f.libelle, ton: tonAg(f.ton));
}

String texteFacturationAg(ContexteEcran c, Fiche r) => agStatutFacturation(r, c.magasin.collection('factures').actives)?.libelle ?? '—';

/// L'appel d'un ticket de la file : en consultation si les constantes sont saisies (ou si c'est une urgence) ; sinon le refus est dit, avec son geste.
bool appelerTicketAg(BuildContext ecran, ContexteEcran c, Fiche t) {
  final Fiche patch;
  try {
    patch = agPatchAppelCircuit(t, acteur(c).nom, c.aujourdhui, etape: etapeTicketAg(c, t));
  } on RefusAg catch (r) {
    _refus(ecran, r);
    return false;
  }
  c.magasin.collection('fileAttente').mettreAJour(t['id'], patch);
  ToastsSigh.afficher(ecran, 'Patient appelé — ${t['numero']}.', type: TypeToast.succes, detail: '${t['patient']}');
  return true;
}

/// « Réaffecter » : confier le patient à un autre médecin, ou le remettre en file commune. Motif obligatoire ; l'ancien praticien reste écrit sur le ticket.
Future<void> reaffecterTicketAg(BuildContext ecran, ContexteEcran c, Fiche t) => modaleFormulaire(ecran,
    titre: 'Réaffecter — ${t['patient']}',
    sousTitre: 'Praticien actuel : ${agVrai(t['praticien']) ? t['praticien'] : 'file commune'}. Le changement est tracé.',
    taille: TailleModale.md,
    libelleOk: 'Réaffecter',
    champs: [
      ChampDef(nom: 'praticien', libelle: 'Nouveau praticien', type: TypeChamp.select, col: ColChamp.plein, options: [
        const OptionChamp('', '— File commune —'),
        ...optionsPraticiensParNom(c.magasin, praticienPrescrit, avecPoste: true),
      ]),
      const ChampDef(nom: 'motif', libelle: 'Motif de la réaffectation', requis: true, col: ColChamp.plein),
    ],
    initial: const {'praticien': ''},
    valider: (v) {
      final Fiche patch;
      try {
        patch = agPatchReaffecter(t, v['praticien'] as String?, '${v['motif'] ?? ''}', acteur(c).nom, c.aujourdhui, etape: etapeTicketAg(c, t));
      } on RefusAg catch (r) {
        return r.message;
      }
      c.magasin.collection('fileAttente').mettreAJour(t['id'], patch);
      ToastsSigh.afficher(ecran, 'Patient réaffecté.',
          type: TypeToast.succes, detail: '${t['patient']} — ${agVrai(patch['praticien']) ? patch['praticien'] : 'file commune'}');
      return null;
    });

// --- l'écran d'appel par box ----------------------------------------------------------------------------------------------------------------

/// Les box de la consultation à l'écran d'appel : le praticien, le ticket en cours, les suivants ; « Suivant » et « Répéter » pour qui peut écrire (absents sinon).
/// Le ticket est ANONYME (numéro seul) ou NOMINATIF selon le réglage de la clinique ; le motif n'y figure jamais.
class SectionBoxAppelAg extends StatelessWidget {
  const SectionBoxAppelAg({super.key, required this.pleinEcran});

  /// Plein écran : grands caractères, aucune commande (c'est l'affichage de la salle d'attente).
  final bool pleinEcran;

  // La section ÉCOUTE elle-même la file, les constantes et les consultations : posée en `const` par ses parents, elle ne serait pas reconstruite par eux.
  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: Listenable.merge([c.magasin.collection('fileAttente'), c.magasin.collection('constantes'), c.magasin.collection('consultations')]),
        builder: (context, _) => _construire(context, c));
  }

  Widget _construire(BuildContext context, ContexteEcran c) {
    final col = c.magasin.collection('fileAttente');
    final nominatif = appelNominatifAg(c);
    final constantes = c.magasin.collection('constantes').actives;
    final consultations = c.magasin.collection('consultations').actives;
    final box = agBoxAppel(col.actives);
    final g = pleinEcran ? 2.0 : 1.0;
    Widget carte(AgBoxAppel b) {
      final enCours = b.enCours;
      return Container(
          key: Key('ag:box:${b.box}'),
          padding: EdgeInsets.all(20 * g),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: JetonsShell.slate200)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(b.box.toUpperCase(), style: TextStyle(color: JetonsShell.slate400, fontSize: 12 * g, letterSpacing: 0.6, fontWeight: FontWeight.w600)),
            Text(b.praticien ?? 'Sans praticien désigné', style: TextStyle(color: JetonsShell.slate700, fontSize: 14 * g, fontWeight: FontWeight.w600)),
            SizedBox(height: 8 * g),
            Text('En consultation', style: TextStyle(color: JetonsShell.slate500, fontSize: 12 * g)),
            Text(enCours == null ? '—' : agLibelleAppel(enCours, nominatif: nominatif),
                style: TextStyle(color: JetonsShell.navy900, fontSize: 30 * g, height: 1.2, fontWeight: FontWeight.w700)),
            SizedBox(height: 8 * g),
            Text('Suivants', style: TextStyle(color: JetonsShell.slate500, fontSize: 12 * g)),
            Text(b.suivants.isEmpty ? '—' : [for (final t in b.suivants) agLibelleAppel(t, nominatif: nominatif)].join('   ·   '),
                style: TextStyle(color: JetonsShell.slate700, fontSize: 16 * g, fontWeight: FontWeight.w600)),
            if (!pleinEcran && c.droit.editer) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                BoutonSigh(
                    key: Key('ag:suivant:${b.box}'),
                    libelle: 'Suivant',
                    icone: LucideIcons.megaphone,
                    taille: TailleBouton.sm,
                    onPressed: () {
                      final t = agSuivantDuBox(b, constantes: constantes, consultations: consultations);
                      if (t == null) {
                        _refus(
                            context,
                            RefusAg(
                                'AUCUN_PATIENT_PRET',
                                b.enAttente == 0 ? 'Personne n’attend dans ce box.' : 'Aucun patient de ce box n’est prêt : les constantes manquent.',
                                b.enAttente == 0 ? 'Aucun geste.' : 'Saisir les constantes des patients en attente.'));
                        return;
                      }
                      appelerTicketAg(context, c, t);
                    }),
                if (enCours != null)
                  BoutonSigh(
                      key: Key('ag:repeter:${b.box}'),
                      libelle: 'Répéter',
                      icone: LucideIcons.repeat,
                      taille: TailleBouton.sm,
                      variante: VarianteBouton.secondaire,
                      onPressed: () {
                        col.mettreAJour(enCours['id'], agPatchRepeterAppel(enCours, acteur(c).nom, c.aujourdhui));
                        ToastsSigh.afficher(context, 'Appel répété — ${enCours['numero']}.', type: TypeToast.info);
                      }),
              ]),
            ],
          ]));
    }

    return LayoutBuilder(builder: (_, w) {
      final n = w.maxWidth >= 1024 ? 3 : (w.maxWidth >= 640 ? 2 : 1);
      final l = (w.maxWidth - 16 * (n - 1)) / n;
      return Wrap(spacing: 16, runSpacing: 16, children: [for (final b in box) SizedBox(width: l - 0.01, child: carte(b))]);
    });
  }
}

/// « Plein écran » : l'affichage de la salle d'attente, sans la coque ni aucune commande ; il se relit seul quand la file change. Échap ou « Quitter » le referme.
Future<void> ouvrirAppelPleinEcranAg(BuildContext ecran) {
  final c = ContexteEcran.of(ecran);
  return Navigator.of(ecran, rootNavigator: true).push<void>(PageRouteBuilder<void>(
      fullscreenDialog: true,
      pageBuilder: (route, _, __) => ContexteEcran.relayer(
          c,
          Scaffold(
              key: const Key('ag:plein-ecran'),
              backgroundColor: JetonsShell.slate100,
              body: SafeArea(
                  child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          const Expanded(
                              child: Text('Appel des patients', style: TextStyle(color: JetonsShell.navy900, fontSize: 36, fontWeight: FontWeight.w700))),
                          BoutonSigh(
                              key: const Key('ag:plein-ecran:quitter'),
                              libelle: 'Quitter le plein écran',
                              icone: LucideIcons.minimize,
                              variante: VarianteBouton.secondaire,
                              onPressed: () => Navigator.of(route).pop()),
                        ]),
                        const SizedBox(height: 24),
                        const Expanded(child: SingleChildScrollView(child: SectionBoxAppelAg(pleinEcran: true))),
                      ])))))));
}
