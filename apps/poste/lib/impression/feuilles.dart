import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/jetons_shell.dart';
import '../kit/qr_code.dart' show QrCodeSigh;
import '../shell/logo_clinique.dart';
import 'entete_papier.dart';
import 'piece.dart';

/// 1 mm = 96/25,4 px logiques : le gabarit imprimé garde ses dimensions physiques à l'aperçu (A4 = 210 × 297 mm, rouleau = 80 mm).
const double pxParMm = 96 / 25.4;
double mm(double v) => v * pxParMm;

const _mono = 'LiberationMono';

/// Rouleau de caisse 80 mm (`P.ticket`) : largeur 80 mm, marge 4 mm, police chasse fixe, tailles 7–11 px de la maquette.
///
/// [largeurMm] : la largeur du papier de l'IMPRIMANTE DE CAISSE réglée par la clinique (Direction de Baguidi, 16/11/2026, E3762), 80 mm par défaut.
class FeuilleTicket extends StatelessWidget {
  const FeuilleTicket(
      {super.key, required this.entree, required this.reference, this.identite, this.largeurMm = imprimanteLargeurDefautMm});
  final EntreeTicket entree;
  final String reference;
  final int largeurMm;

  /// L'identité en force à la date du ticket (`P.ticket({date})`).
  final IdentiteImprimee? identite;

  @override
  Widget build(BuildContext context) {
    final id = identite ?? IdentiteImprimee.semence;
    final lignes = lignesTicketCaisse(entree, identite: id);
    return Container(
      key: const Key('impression:ticket'),
      width: mm(largeurMm.toDouble()),
      padding: EdgeInsets.all(mm(4)),
      color: Colors.white,
      child: DefaultTextStyle(
        style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 9,
            height: 1.375,
            color: JetonsShell.slate900),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Le logo de la clinique, s'il existe dans son identité (Direction, 06/12/2026).
          if (id.logo.trim().isNotEmpty)
            const Padding(
                key: Key('impression:ticket-logo'),
                padding: EdgeInsets.only(bottom: 4),
                child: Center(child: LogoClinique(largeur: 56, hauteur: 56, impression: true))),
          ..._corps(lignes),
          Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Réf. $reference',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 7, color: JetonsShell.slate400))),
        ]),
      ),
    );
  }

  /// Les lignes du ticket de caisse : les lignes « cadre » consécutives forment UN cadre bordé (identité de la clinique), les autres se rendent une à une.
  List<Widget> _corps(List<LigneTicket> lignes) {
    final out = <Widget>[];
    final cadre = <LigneTicket>[];
    void vider() {
      if (cadre.isEmpty) return;
      out.add(Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(border: Border.all(color: JetonsShell.slate900)),
          child: Column(children: [for (final c in cadre) _ligne(c)])));
      cadre.clear();
    }

    for (var i = 0; i < lignes.length; i++) {
      final l = lignes[i];
      if (l.style == StyleLigne.cadre || l.style == StyleLigne.cadreTitre) {
        cadre.add(l);
      } else if (l.style == StyleLigne.qr) {
        // Le bloc fiscal du modèle de la clinique : le QR code à GAUCHE, les lignes « MECeF … » qui le suivent à DROITE.
        vider();
        final fiscales = <LigneTicket>[];
        while (i + 1 < lignes.length && lignes[i + 1].style == StyleLigne.fiscal) {
          fiscales.add(lignes[++i]);
        }
        out.add(fiscales.isEmpty
            ? _ligne(l)
            : Padding(
                key: const Key('impression:ticket-bloc-fiscal'),
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  QrCodeSigh(l.gauche, taille: 84, libelle: 'QR code MECeF/DGI'),
                  const SizedBox(width: 6),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [for (final f in fiscales) _ligne(f)])),
                ])));
      } else if (l.style == StyleLigne.paireCadre) {
        // Le cadre des parts : les paires consécutives forment un tableau bordé à deux colonnes.
        vider();
        final parts = [l];
        while (i + 1 < lignes.length && lignes[i + 1].style == StyleLigne.paireCadre) {
          parts.add(lignes[++i]);
        }
        const trait = BorderSide(color: JetonsShell.slate900, width: 0.8);
        const s = TextStyle(fontWeight: FontWeight.w700);
        out.add(Container(
            key: const Key('impression:ticket-cadre-parts'),
            margin: const EdgeInsets.symmetric(vertical: 4),
            decoration: const BoxDecoration(border: Border.fromBorderSide(trait)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final (j, p) in parts.indexed)
                Container(
                    decoration: BoxDecoration(border: j == 0 ? null : const Border(top: trait)),
                    child: IntrinsicHeight(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3), child: Text(p.gauche, style: s))),
                      Container(width: 0.8, color: JetonsShell.slate900),
                      Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3), child: Text(p.droite ?? '', textAlign: TextAlign.right, style: s))),
                    ]))),
            ])));
      } else {
        vider();
        out.add(_ligne(l));
      }
    }
    vider();
    return out;
  }

  Widget _ligne(LigneTicket l) {
    if (l.estTableau) {
      final c = l.cellules!;
      final s = TextStyle(fontWeight: l.gras ? FontWeight.w700 : FontWeight.w400, fontSize: 8);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 5, child: Text(c[0], style: s)),
        Expanded(flex: 1, child: Text(c[1], textAlign: TextAlign.right, style: s)),
        Expanded(flex: 2, child: Text(c[2], textAlign: TextAlign.right, style: s)),
        Expanded(flex: 2, child: Text(c[3], textAlign: TextAlign.right, style: s)),
      ]);
    }
    if (l.estPaire) {
      final s =
          TextStyle(fontWeight: l.gras ? FontWeight.w700 : FontWeight.w400);
      return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(child: Text(l.gauche, style: s)),
            const SizedBox(width: 8),
            Text(l.droite!, textAlign: TextAlign.right, style: s),
          ]);
    }
    return switch (l.style) {
      StyleLigne.cadreTitre => Text(l.gauche,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, height: 1.25)),
      StyleLigne.cadre => Text(l.gauche, textAlign: TextAlign.center, style: const TextStyle(fontSize: 8)),
      StyleLigne.entete => Padding(padding: const EdgeInsets.only(left: 2), child: Text(l.gauche, style: const TextStyle(fontSize: 8))),
      // Le modèle du ticket de la clinique (06/12/2026) : « FACTURE » en gros, la désignation qui passe à la ligne, le filet fin, la formule d'arrêté en italique
      // souligné, le pied en majuscules italiques, la mention de réédition.
      StyleLigne.grandTitre => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(l.gauche, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, height: 1.2, letterSpacing: 1))),
      StyleLigne.designation => Text(l.gauche, softWrap: true, style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w600)),
      StyleLigne.filet => const Padding(padding: EdgeInsets.symmetric(vertical: 3), child: Divider(height: 1, thickness: 0.6, color: JetonsShell.slate400)),
      StyleLigne.arrete => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(l.gauche,
              style: const TextStyle(fontSize: 8, fontStyle: FontStyle.italic, decoration: TextDecoration.underline))),
      StyleLigne.pied => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(l.gauche,
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 9, fontStyle: FontStyle.italic, fontWeight: FontWeight.w700))),
      StyleLigne.duplicata => Center(
          child: Container(
              key: const Key('impression:ticket-duplicata'),
              margin: const EdgeInsets.symmetric(vertical: 2),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(border: Border.all(color: JetonsShell.slate900)),
              child: Text(l.gauche, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 2)))),
      StyleLigne.fiscal => Text(l.gauche, style: const TextStyle(fontFamily: _mono, fontSize: 8)),
      // Le QR code rendu par la DGI à la confirmation (contenu dans la ligne), centré sur le rouleau.
      StyleLigne.qr => Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: QrCodeSigh(l.gauche, taille: 96, libelle: 'QR code MECeF/DGI'))),
      StyleLigne.titre => Text(l.gauche,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w800, height: 1.25)),
      StyleLigne.centre => Text(l.gauche,
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 8)),
      StyleLigne.centreGras => Text(l.gauche,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700)),
      StyleLigne.lettres => Text(l.gauche,
          style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w600)),
      StyleLigne.separateur => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(l.gauche,
              style: const TextStyle(height: 1, color: JetonsShell.slate400))),
      _ => Text(l.gauche),
    };
  }
}

/// Feuille A4 (`P.etat`) : 210 × 297 mm, marge 12 mm. En-tête légal en trois zones (`EnteteLegal`, P0-13) puis double filet rouge cœur / bleu santé.
class FeuilleA4 extends StatelessWidget {
  const FeuilleA4({super.key, required this.piece});
  final PieceA4 piece;

  @override
  Widget build(BuildContext context) => piece.liasse != null ? _feuilleLiasse(piece.liasse!) : _feuilleClinique(context);

  /// La page de liasse fiscale : en-tête du formulaire (ministère, cabinet, QR du code de dépôt), date de dépôt, dénomination, IFU, titre, tableau, pied de la Direction Générale des Impôts.
  Widget _feuilleLiasse(EnteteLiasse l) => Container(
        key: const Key('impression:a4'),
        width: mm(210),
        constraints: BoxConstraints(minHeight: mm(297)),
        padding: EdgeInsets.all(mm(12)),
        color: Colors.white,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Inter', fontSize: 9, height: 1.4, color: JetonsShell.slate900),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  flex: 4,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final t in EnteteLiasse.ministere) Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 9.5)),
                  ])),
              Expanded(
                  flex: 3,
                  child: Column(children: [
                    for (var i = 0; i < EnteteLiasse.cabinet.length; i++)
                      Text(EnteteLiasse.cabinet[i], style: TextStyle(fontSize: 8, fontWeight: i == 2 ? FontWeight.w700 : FontWeight.w400)),
                  ])),
              Expanded(
                  flex: 3,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    QrCodeSigh(l.code, key: const Key('apercu:qr-liasse'), taille: mm(18), libelle: 'Code de dépôt'),
                    Text('CODE : ${l.code}', style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w700)),
                  ])),
            ]),
            const SizedBox(height: 14),
            for (final (a, b) in l.lignes)
              Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Row(children: [
                    SizedBox(width: mm(42), child: Text(a, style: const TextStyle(fontWeight: FontWeight.w600))),
                    Text(b),
                  ])),
            const SizedBox(height: 10),
            Center(child: Text(piece.titre.toUpperCase(), key: const Key('impression:titre'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
            if (piece.sousTitre != null) Center(child: Text(piece.sousTitre!, style: const TextStyle(fontSize: 8.5))),
            const SizedBox(height: 8),
            for (final b in piece.blocs) Padding(padding: const EdgeInsets.only(bottom: 10), child: _bloc(b)),
            if (piece.signatures.isNotEmpty) _signatures(),
            const SizedBox(height: 16),
            Center(child: Text(EnteteLiasse.pied, key: const Key('impression:pied'), style: const TextStyle(fontSize: 7, fontWeight: FontWeight.w700))),
          ]),
        ),
      );

  Widget _feuilleClinique(BuildContext context) => Container(
        key: const Key('impression:a4'),
        width: mm(piece.paysage ? 297 : 210),
        constraints: BoxConstraints(minHeight: mm(piece.paysage ? 210 : 297)),
        padding: EdgeInsets.all(mm(12)),
        color: Colors.white,
        child: DefaultTextStyle.merge(
          style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 10,
              height: 1.625,
              color: JetonsShell.slate900),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _entete(),
            for (final b in piece.blocsAvantTitre) Padding(padding: const EdgeInsets.only(top: 12), child: _bloc(b)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(children: [
                Container(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                    decoration: const BoxDecoration(
                        border: Border(
                            bottom: BorderSide(
                                color: JetonsShell.navy900, width: 2))),
                    child: Text(piece.titre.toUpperCase(),
                        key: const Key('impression:titre'),
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            color: JetonsShell.navy950,
                            height: 1.5))),
                if (piece.sousTitre != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(piece.sousTitre!,
                          style: const TextStyle(color: JetonsShell.slate600))),
              ]),
            ),
            if (piece.filtres.isNotEmpty) _filtres(),
            if (piece.cartouche.isNotEmpty) _cartouche(),
            for (final b in piece.blocs)
              Padding(
                  padding: const EdgeInsets.only(bottom: 12), child: _bloc(b)),
            if (piece.lieuDate)
              Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Text(IdentiteClinique.faitA(dateLong(piece.edite)),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                          fontStyle: FontStyle.italic,
                          color: JetonsShell.slate700))),
            if (piece.signatures.isNotEmpty) _signatures(),
            _pied(),
          ]),
        ),
      );

  Widget _entete() => EnteteLegal(identite: piece.identiteImprimee);

  Widget _filtres() => Container(
        key: const Key('impression:filtres'),
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
            border: Border.all(color: JetonsShell.slate300),
            borderRadius: BorderRadius.circular(4)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('FILTRES APPLIQUÉS À CET ÉTAT',
              style: TextStyle(
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                  color: JetonsShell.slate600)),
          Wrap(spacing: 16, runSpacing: 4, children: [
            for (final f in piece.filtres)
              Text.rich(TextSpan(children: [
                TextSpan(
                    text: '${f.$1} : ',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                TextSpan(text: f.$2)
              ])),
          ]),
          const Text(
              'L’état ne porte que les enregistrements retenus par ces filtres.',
              style: TextStyle(
                  fontStyle: FontStyle.italic, color: JetonsShell.slate500)),
        ]),
      );

  Widget _cartouche() => Container(
        key: const Key('impression:cartouche'),
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
            border: Border.all(color: JetonsShell.slate300),
            borderRadius: BorderRadius.circular(4)),
        child: Wrap(spacing: 24, runSpacing: 4, children: [
          for (final p in piece.cartouche)
            SizedBox(
                width: 300,
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: '${p.$1} : ',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  TextSpan(text: p.$2),
                ]))),
        ]),
      );

  /// Une ligne de texte riche à l'aperçu : mêmes types, mêmes mises en forme que le PDF (`_ligneRichePdf`).
  Widget _ligneRiche(LigneRiche l) {
    final taille = l.type == TypeLigneRiche.titre ? (l.niveau == 1 ? 15.0 : (l.niveau == 2 ? 13.5 : 12.0)) : 11.5;
    final tete = switch (l.type) {
      TypeLigneRiche.puce => '•  ',
      TypeLigneRiche.numero => '${l.numero}.  ',
      TypeLigneRiche.citation => '«  ',
      _ => '',
    };
    final base = TextStyle(fontSize: taille, height: 1.35, color: JetonsShell.slate800, fontWeight: l.type == TypeLigneRiche.titre ? FontWeight.w700 : FontWeight.w400);
    final align = switch (l.alignement) { 'centre' => TextAlign.center, 'droite' => TextAlign.right, 'justifie' => TextAlign.justify, _ => TextAlign.left };
    return Padding(
        padding: EdgeInsets.only(left: l.retrait * 20.0 + (tete.isEmpty ? 0 : 12), bottom: l.type == TypeLigneRiche.titre ? 4 : 2, top: l.type == TypeLigneRiche.titre ? 4 : 0),
        child: Text.rich(
            TextSpan(style: base, children: [
              if (tete.isNotEmpty) TextSpan(text: tete),
              if (l.passages.isEmpty) const TextSpan(text: ' '),
              for (final x in l.passages)
                TextSpan(
                    text: x.texte,
                    style: TextStyle(
                        fontWeight: x.gras ? FontWeight.w700 : null,
                        fontStyle: (x.italique || l.type == TypeLigneRiche.citation) ? FontStyle.italic : null,
                        decoration: TextDecoration.combine([if (x.souligne || x.lien != null) TextDecoration.underline, if (x.barre) TextDecoration.lineThrough]))),
            ]),
            textAlign: align));
  }

  Widget _bloc(BlocPiece b) => switch (b) {
        BlocTableau() => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (b.titre != null)
                Padding(
                    padding: const EdgeInsets.only(bottom: 4, top: 4),
                    child: Text(b.titre!.toUpperCase(),
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: b.alerte
                                ? JetonsShell.danger700
                                : JetonsShell.navy900))),
              _tableau(b.tableau),
            ],
          ),
        BlocTexte() => Text(b.texte,
            style: TextStyle(
                fontWeight: b.gras ? FontWeight.w600 : FontWeight.w400,
                fontStyle: b.italique ? FontStyle.italic : FontStyle.normal,
                color: JetonsShell.slate800)),
        BlocRiche() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final l in b.lignes) _ligneRiche(l)]),
        SautDePage() => const SizedBox(height: 32),
        BlocDessin() => _dessin(b),
        BlocFormulaire() => _formulaire(b),
        BlocCadreFiscal() => Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(border: Border.all(color: JetonsShell.slate400)),
            child: Stack(alignment: Alignment.center, children: [
              if (b.echantillon)
                const Positioned.fill(
                    child: IgnorePointer(
                        child: Center(
                            child: Opacity(
                                opacity: 0.12,
                                child: Text('ÉCHANTILLON — SANS VALEUR FISCALE',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: JetonsShell.danger700)))))),
              Column(children: [
                Text(b.titre, style: const TextStyle(fontWeight: FontWeight.w700, color: JetonsShell.slate600)),
                for (final l in b.lignes) Text(l, textAlign: TextAlign.center, style: const TextStyle(color: JetonsShell.slate600)),
                const SizedBox(height: 4),
                QrCodeSigh(b.qr, key: const Key('apercu:qr-fiscal'), taille: mm(28), libelle: 'Code QR fiscal'),
                const SizedBox(height: 4),
                if (b.contenuQr != null) Text(b.contenuQr!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 8, color: JetonsShell.slate600)),
                if (b.pied != null) Text(b.pied!, textAlign: TextAlign.center, style: const TextStyle(color: JetonsShell.slate600)),
              ]),
            ])),
        BlocEnteteFacture() => _enteteFacture(b),
        BlocColonnes() => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                flex: b.flexGauche,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final x in b.gauche) Padding(padding: const EdgeInsets.only(bottom: 6), child: _bloc(x)),
                ])),
            const SizedBox(width: 24),
            Expanded(
                flex: b.flexDroite,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final x in b.droite) Padding(padding: const EdgeInsets.only(bottom: 6), child: _bloc(x)),
                ])),
          ]),
        // Le QR a la même taille à l'aperçu qu'au papier.
        BlocQr() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            QrCodeSigh(b.texte, key: const Key('apercu:qr'), taille: mm(b.coteMm), libelle: b.legende ?? 'Code QR'),
            if (b.legende != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(b.legende!, style: const TextStyle(fontSize: 11, color: JetonsShell.slate600))),
          ]),
      };

  /// L'EN-TÊTE D'UNE FACTURE (modèle de facture adressée à l'assureur, 10/12/2026) : opérateur et bloc fiscal (ou cadre de la pro-forma) à gauche, date et cadres à droite.
  Widget _enteteFacture(BlocEnteteFacture b) {
    const gras = TextStyle(fontWeight: FontWeight.w700, color: JetonsShell.slate900);
    Widget cadre(CadreFacture c) => Container(
        key: Key('impression:facture:cadre:${c.titre}'),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(border: Border.all(color: JetonsShell.slate400, width: 0.8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              color: JetonsShell.slate900,
              child: Text(c.titre.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white))),
          Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (c.lignes.isEmpty) const Text(' '),
                for (final (i, l) in c.lignes.indexed) Text(l, style: i == 0 ? gras : null),
              ])),
        ]));
    final m = b.mecef;
    return Row(key: const Key('impression:facture:entete'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('OPERATEUR : ${b.operateur}', style: gras),
        const SizedBox(height: 4),
        if (m != null)
          Container(
              key: const Key('impression:facture:mecef'),
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(border: Border.all(color: JetonsShell.slate400, width: 0.8)),
              child: Stack(children: [
                if (m.echantillon)
                  const Positioned.fill(
                      child: IgnorePointer(
                          child: Center(
                              child: Opacity(
                                  opacity: 0.15,
                                  child: Text('ÉCHANTILLON — SANS VALEUR FISCALE',
                                      textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: JetonsShell.danger700)))))),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  QrCodeSigh(m.qr, key: const Key('apercu:qr-fiscal'), taille: mm(22), libelle: 'Code QR fiscal'),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Center(child: Text('CODE MECeF/DGI')),
                    Center(child: Text(m.code, style: gras)),
                    for (final l in m.lignes) Text(l, style: const TextStyle(fontSize: 9)),
                  ])),
                ]),
              ]))
        else if (b.avertissement != null)
          Container(
              key: const Key('impression:facture:pro-forma'),
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(border: Border.all(color: JetonsShell.danger700, width: 0.8)),
              child: Text(b.avertissement!, style: const TextStyle(fontWeight: FontWeight.w600, color: JetonsShell.danger700))),
      ])),
      const SizedBox(width: 24),
      Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('DATE : ${b.date}', style: gras),
        const SizedBox(height: 4),
        for (final c in b.cadres) cadre(c),
      ])),
    ]);
  }

  /// Le dessin vectoriel de l'aperçu : les mêmes primitives, en millimètres, que le PDF.
  Widget _dessin(BlocDessin b) => CustomPaint(size: Size(mm(b.largeurMm), mm(b.hauteurMm)), painter: _PeintreDessin(b));

  /// Le formulaire imprimé : cellules bordées (bord droit et bas tracés une fois), lignes de morceaux, groupe à cellule haute.
  Widget _formulaire(BlocFormulaire b) {
    const trait = BorderSide(color: JetonsShell.slate900, width: 0.8);
    const st = TextStyle(fontSize: 8.5, height: 1.35, color: JetonsShell.slate900);
    Widget part(PartForm p, [double? t]) => switch (p) {
          TxtForm() => Text(p.texte, style: st.copyWith(fontSize: t, fontWeight: p.gras ? FontWeight.w700 : FontWeight.w400, fontStyle: p.italique ? FontStyle.italic : FontStyle.normal)),
          CaseForm() => Row(mainAxisSize: MainAxisSize.min, children: [
              if (!p.apres && p.libelle.isNotEmpty) Text('${p.libelle} ', style: st.copyWith(fontSize: t)),
              Container(
                  width: 11,
                  height: 11,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(border: Border.all(color: JetonsShell.slate900, width: 0.8)),
                  child: p.cochee ? const Text('X', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, height: 1)) : null),
              if (!p.apres) const SizedBox(width: 8),
              if (p.apres && p.libelle.isNotEmpty) Text(' ${p.libelle}', style: st.copyWith(fontSize: t)),
            ]),
          PointsForm() => p.valeur.trim().isEmpty
              ? Text(pointillesForm(p.largeurMm), style: st.copyWith(color: JetonsShell.slate400))
              : Text(p.valeur, style: st.copyWith(decoration: TextDecoration.underline, decorationStyle: TextDecorationStyle.dotted)),
        };
    Widget cellule(CelluleForm c, {required bool dernier, required bool bas}) => Expanded(
        flex: c.flex,
        child: Container(
            constraints: BoxConstraints(minHeight: mm(c.hauteurMm)),
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: b.serre ? 0.6 : 2),
            decoration: BoxDecoration(border: Border(right: dernier ? BorderSide.none : trait, bottom: bas ? trait : BorderSide.none)),
            child: Column(crossAxisAlignment: c.centre ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
              for (final l in c.lignes)
                Wrap(alignment: c.centre ? WrapAlignment.center : WrapAlignment.start, crossAxisAlignment: WrapCrossAlignment.center, spacing: 0, children: [for (final p in l) part(p, c.taille)]),
            ])));
    Widget rangee(RangeeForm r, {required bool bas}) =>
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = 0; i < r.cellules.length; i++) cellule(r.cellules[i], dernier: i == r.cellules.length - 1, bas: bas)]));
    Widget ligne(LigneFormulaire l, {required bool bas}) => switch (l) {
          RangeeForm() => rangee(l, bas: bas),
          GroupeForm() => IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (l.avant != null) ...[
                  Expanded(
                      flex: l.flexAvant,
                      child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(border: Border(bottom: bas ? trait : BorderSide.none)),
                          child: Column(crossAxisAlignment: l.avant!.centre ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
                            for (final x in l.avant!.lignes) Wrap(children: [for (final p in x) part(p, l.avant!.taille)])
                          ]))),
                  Container(width: 0.8, color: JetonsShell.slate900),
                ],
                Expanded(flex: l.flexGauche, child: Column(children: [for (var i = 0; i < l.gauche.length; i++) rangee(l.gauche[i], bas: i < l.gauche.length - 1 || bas)])),
                Container(width: 0.8, color: JetonsShell.slate900),
                Expanded(flex: l.flexDroite, child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(border: Border(bottom: bas ? trait : BorderSide.none)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final x in l.droite.lignes) Wrap(children: [for (final p in x) part(p, l.droite.taille)])]))),
              ])),
        };
    return Container(
        decoration: BoxDecoration(border: Border.all(color: JetonsShell.slate900, width: 0.8)),
        child: Column(children: [for (var i = 0; i < b.lignes.length; i++) ligne(b.lignes[i], bas: i < b.lignes.length - 1)]));
  }

  /// RÈGLE UNIQUE des tableaux imprimés (aperçu ET PDF) : toutes les cellules d'une rangée ont la hauteur de la plus haute (`intrinsicHeight`),
  /// le texte est aligné EN HAUT de sa cellule (les montants à droite), et les bordures sont tracées UNE fois par le tableau (`TableBorder.all`),
  /// jamais cellule par cellule : des conteneurs indépendants se décalaient d'une colonne à l'autre dès qu'une cellule passait sur deux lignes.
  /// Le fond de l'en-tête et de la ligne de total est porté par la RANGÉE.
  Widget _tableau(TableauEtat t) {
    final pied = t.pied;
    Widget cellule(String s, {bool droite = false, bool entete = false, bool total = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Align(
            alignment: droite ? Alignment.topRight : Alignment.topLeft,
            child: Text(s,
                textAlign: droite ? TextAlign.right : TextAlign.left,
                style: TextStyle(
                    height: 1.3,
                    fontWeight: entete ? FontWeight.w600 : (total ? FontWeight.w700 : FontWeight.w400),
                    fontFeatures: droite ? const [FontFeature.tabularFigures()] : null))));
    return Table(
        key: const Key('impression:tableau'),
        defaultColumnWidth: const IntrinsicColumnWidth(flex: 1),
        defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
        border: TableBorder.all(color: JetonsShell.slate300, width: 0.5),
        children: [
          TableRow(decoration: const BoxDecoration(color: JetonsShell.slate100), children: [
            for (final c in t.colonnes) cellule(c.libelle, droite: c.droite, entete: true)
          ]),
          for (final r in t.cellules)
            TableRow(children: [
              for (var i = 0; i < r.length; i++) cellule(r[i], droite: t.colonnes[i].droite)
            ]),
          if (pied != null)
            TableRow(decoration: const BoxDecoration(color: JetonsShell.slate50), children: [
              for (var i = 0; i < pied.length; i++) cellule(pied[i], droite: t.colonnes[i].droite, total: true)
            ]),
        ]);
  }

  Widget _signatures() => Padding(
        padding: const EdgeInsets.only(top: 32),
        child: Row(children: [
          for (final s in piece.signatures.take(4))
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(children: [
                  Text(s.role,
                      style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: JetonsShell.slate700)),
                  const SizedBox(height: 40),
                  const Divider(height: 1, color: JetonsShell.slate400),
                  // Le NOM du signataire EN BAS, sous la ligne de signature (Direction, 06/12/2026).
                  if (s.nom != null && s.nom!.trim().isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(s.nom!,
                            key: const Key('impression:signature:nom'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: JetonsShell.slate900))),
                  Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(s.mention,
                          style: const TextStyle(
                              fontSize: 8, color: JetonsShell.slate400))),
                ]),
              ),
            ),
        ]),
      );

  Widget _pied() => Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Container(
        key: const Key('impression:pied'),
        padding: const EdgeInsets.only(top: 8),
        decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: JetonsShell.slate300))),
        child: DefaultTextStyle.merge(
          style: const TextStyle(
              fontSize: 8, height: 1.4, color: JetonsShell.slate500),
          child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(EnteteTroisZones.depuis(piece.identiteImprimee).piedLegal),
                  Text(
                      'Document généré par ${piece.utilisateur} le ${dateHeure(piece.edite)}'),
                ]),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('Réf. document : ${piece.reference}',
                      style: const TextStyle(fontFamily: _mono)),
                  Text(EnteteTroisZones.depuis(piece.identiteImprimee).editeDepuis),
                ]),
              ]),
        ),
      ));
}


// ---------------------------------------------------------------------------------------------------------------------------------------------
// Fiche documentaire PAYSAGE (organigramme) : toutes les cotes viennent de `GabaritFichePaysage`, la scène du domaine, la fiche de la base.
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les pages d'une fiche paysage, l'une sous l'autre, chacune à 297 × 210 mm : l'aperçu montre ce que le PDF imprime.
class FeuilleFichePaysage extends StatelessWidget {
  const FeuilleFichePaysage({super.key, required this.fiche});
  final FichePaysage fiche;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < fiche.pages.length; i++) ...[
          if (i > 0) const SizedBox(height: 16),
          _page(i),
        ]
      ]);

  Widget _page(int i) {
    const g = GabaritFichePaysage();
    final page = fiche.pages[i];
    return Container(
      key: Key('impression:fiche:$i'),
      width: mm(g.largeur),
      height: mm(g.hauteur),
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(mm(g.margeCote), mm(g.margeHaut), mm(g.margeCote), mm(g.margeBas)),
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Inter', fontSize: 10, height: 1.2, color: JetonsShell.anthracite900),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: _cartouche(i)),
          SizedBox(height: mm(g.ecartContenu)),
          Expanded(
              child: switch (page) {
            PageGraphe() => _Graphe(scene: page.scene),
            PageLegende() => _legende(page),
          }),
          _pied(),
        ]),
      ),
    );
  }

  Widget _cartouche(int i) {
    const g = GabaritFichePaysage();
    final bord = Border.all(color: JetonsShell.anthracite900, width: 0.8);
    const trait = BorderSide(color: JetonsShell.anthracite900, width: 0.8);
    final droite = fiche.cartouche(i);
    return Container(
      key: Key('impression:fiche:cartouche:$i'),
      width: mm(g.cartoucheLargeur),
      height: mm(g.cartoucheHauteur),
      decoration: BoxDecoration(border: bord),
      child: Row(children: [
        Expanded(
            flex: g.colonnes[0],
            child: Container(
                decoration: const BoxDecoration(border: Border(right: trait)),
                padding: const EdgeInsets.all(2),
                child: const Center(child: LogoClinique(largeur: 70, hauteur: 70, impression: true)))),
        Expanded(
            flex: g.colonnes[1],
            child: Column(children: [
              Expanded(
                  flex: g.etagesTitre[0],
                  child: Container(
                      decoration: const BoxDecoration(border: Border(bottom: trait)),
                      alignment: Alignment.center,
                      child: Text(fiche.fiche.titreHaut, style: const TextStyle(fontSize: 11)))),
              Expanded(
                  flex: g.etagesTitre[1],
                  child: Container(
                      alignment: Alignment.center,
                      child: Text(fiche.fiche.titre,
                          style: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w700, fontSize: 11, color: JetonsShell.sante600)))),
            ])),
        Expanded(
            flex: g.colonnes[2],
            child: Container(
                decoration: const BoxDecoration(border: Border(left: trait)),
                child: Column(children: [
                  for (var k = 0; k < droite.length; k++)
                    Expanded(
                        flex: g.lignesDroite[k],
                        child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(border: k < droite.length - 1 ? const Border(bottom: trait) : null),
                            padding: const EdgeInsets.only(left: 4),
                            alignment: Alignment.centerLeft,
                            child: Text(droite[k], style: const TextStyle(fontSize: 9)))),
                ]))),
      ]),
    );
  }

  Widget _legende(PageLegende page) {
    const g = GabaritFichePaysage();
    return Padding(
        key: const Key('impression:fiche:legende'),
        padding: EdgeInsets.only(left: mm(g.legendeGauche - g.margeCote), top: mm(g.legendeHaut)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final l in page.lignes)
            SizedBox(
                height: mm(g.legendeLigne),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: l.code, style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: ' : ${l.libelle}'),
                ]), style: TextStyle(fontSize: g.legendeCorps * 96 / 72))),
        ]));
  }

  Widget _pied() => Container(
        key: const Key('impression:fiche:pied'),
        height: mm(const GabaritFichePaysage().hauteurPied),
        alignment: Alignment.bottomCenter,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final l in fiche.pied) Text(l, textAlign: TextAlign.center, style: const TextStyle(fontSize: 8.5, height: 1.25)),
          Text(fiche.fiche.mention, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, height: 1.3, color: JetonsShell.coeur500)),
          Text(fiche.tracabilite, textAlign: TextAlign.center, style: const TextStyle(fontSize: 6.5, height: 1.4, color: JetonsShell.slate500)),
        ]),
      );
}

/// Le graphe : traits fins, cases foncées à étiquette claire, numéros de niveau en marge. Les positions sont celles de la scène, mises à l'échelle de la zone.
class _Graphe extends StatelessWidget {
  const _Graphe({required this.scene});
  final SceneOrganigramme scene;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        const g = GabaritFichePaysage();
        final a = ajusterScene(scene, c.maxWidth, c.maxHeight);
        final e = a.echelle;
        return SizedBox(
            key: const Key('impression:fiche:graphe'),
            width: c.maxWidth,
            height: c.maxHeight,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: CustomPaint(painter: _PeintreTraits(scene, a))),
              for (final n in scene.niveaux)
                Positioned(
                    left: a.dx + n.x * e - 20,
                    top: a.dy + n.y * e - scene.police * e * 0.7,
                    width: 40,
                    child: Text('${n.n}', textAlign: TextAlign.center, style: TextStyle(fontSize: scene.police * e * 1.1, height: 1.2))),
              for (final k in scene.cases)
                Positioned(
                    key: Key('case:${k.id}'),
                    left: a.dx + k.x * e,
                    top: a.dy + k.y * e,
                    width: k.l * e,
                    height: k.h * e,
                    child: Container(
                        decoration: BoxDecoration(color: JetonsShell.sante600, border: Border.all(color: JetonsShell.sante800, width: g.bordUnites * e)),
                        padding: EdgeInsets.symmetric(horizontal: g.insetX * e, vertical: g.insetY * e),
                        child: Container(
                            color: JetonsShell.sante100,
                            alignment: Alignment.center,
                            child: k.titre.isEmpty
                                ? Text(k.texte,
                                    textAlign: TextAlign.center,
                                    maxLines: 3,
                                    overflow: TextOverflow.clip,
                                    style: TextStyle(fontSize: scene.police * e, height: 1.1, color: JetonsShell.anthracite900))
                                // Le titre porté par le titulaire, sous le code : « (SG) ». La boîte a grandi pour deux lignes (voir la scène).
                                : Column(mainAxisSize: MainAxisSize.min, children: [
                                    Text(k.texte,
                                        textAlign: TextAlign.center,
                                        maxLines: 3,
                                        overflow: TextOverflow.clip,
                                        style: TextStyle(fontSize: scene.police * e, height: 1.1, color: JetonsShell.anthracite900)),
                                    Text(k.titre,
                                        key: Key('titre:${k.id}'),
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        overflow: TextOverflow.clip,
                                        style: TextStyle(fontSize: scene.police * e * 0.8, height: 1.1, color: JetonsShell.anthracite900)),
                                  ])))),
            ]));
      });
}

class _PeintreTraits extends CustomPainter {
  _PeintreTraits(this.scene, this.a);
  final SceneOrganigramme scene;
  final AjustementScene a;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = JetonsShell.sante600
      ..strokeWidth = mm(const GabaritFichePaysage().traitMm)
      ..style = PaintingStyle.stroke;
    for (final t in scene.traits) {
      canvas.drawLine(Offset(a.dx + t.x1 * a.echelle, a.dy + t.y1 * a.echelle), Offset(a.dx + t.x2 * a.echelle, a.dy + t.y2 * a.echelle), p);
    }
  }

  @override
  bool shouldRepaint(_PeintreTraits o) => o.scene != scene || o.a.echelle != a.echelle;
}


/// Le peintre des primitives de [BlocDessin] : millimètres vers pixels logiques, texte posé par `TextPainter`.
class _PeintreDessin extends CustomPainter {
  _PeintreDessin(this.b);
  final BlocDessin b;

  @override
  void paint(Canvas canvas, Size size) {
    Color gris(double g) => Color.fromARGB(255, (g * 255).round(), (g * 255).round(), (g * 255).round());
    for (final p in b.primitives) {
      switch (p) {
        case TraitD():
          final pt = Paint()
            ..color = gris(p.gris)
            ..strokeWidth = mm(p.epaisseur)
            ..style = PaintingStyle.stroke;
          if (p.tirets) {
            final dx = mm(p.x2 - p.x1), dy = mm(p.y2 - p.y1);
            final n = (math.sqrt(dx * dx + dy * dy) / mm(1.4)).floor();
            for (var i = 0; i < n; i += 2) {
              canvas.drawLine(Offset(mm(p.x1) + dx * i / n, mm(p.y1) + dy * i / n), Offset(mm(p.x1) + dx * (i + 1) / n, mm(p.y1) + dy * (i + 1) / n), pt);
            }
          } else {
            canvas.drawLine(Offset(mm(p.x1), mm(p.y1)), Offset(mm(p.x2), mm(p.y2)), pt);
          }
        case RectD():
          final r = Rect.fromLTWH(mm(p.x), mm(p.y), mm(p.l), mm(p.h));
          if (p.remplissage != null) canvas.drawRect(r, Paint()..color = gris(p.remplissage!));
          canvas.drawRect(r, Paint()..color = Colors.black..style = PaintingStyle.stroke..strokeWidth = mm(p.epaisseur));
        case CercleD():
          canvas.drawCircle(Offset(mm(p.x), mm(p.y)), mm(p.r), Paint()..color = Colors.black..style = p.plein ? PaintingStyle.fill : PaintingStyle.stroke..strokeWidth = mm(p.epaisseur));
        case CroixD():
          final pt = Paint()..color = Colors.black..strokeWidth = mm(p.epaisseur);
          canvas.drawLine(Offset(mm(p.x - p.t), mm(p.y - p.t)), Offset(mm(p.x + p.t), mm(p.y + p.t)), pt);
          canvas.drawLine(Offset(mm(p.x - p.t), mm(p.y + p.t)), Offset(mm(p.x + p.t), mm(p.y - p.t)), pt);
        case TexteD():
          final tp = TextPainter(
              text: TextSpan(text: p.texte, style: TextStyle(fontFamily: 'Inter', fontSize: p.taille * 1.33, fontWeight: p.gras ? FontWeight.w700 : FontWeight.w400, color: Colors.black)),
              textDirection: TextDirection.ltr)
            ..layout();
          tp.paint(canvas, Offset(mm(p.x) - (p.centre ? tp.width / 2 : 0), mm(p.y) - tp.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PeintreDessin old) => old.b != b;
}
