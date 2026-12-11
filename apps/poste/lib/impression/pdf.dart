import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/painting.dart' show Color;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/jetons_shell.dart';
import '../kit/qr_code.dart' show QrCodeSigh;
import '../shell/logo_clinique.dart';
import 'piece.dart';

/// Génération PDF des mêmes pièces que l'aperçu — à partir des MÊMES lignes (`lignesTicket`, `TableauEtat.pied`) : l'écran et le papier
/// ne peuvent pas diverger. Polices Liberation (métriques d'Arial/Courier, licence SIL OFL) : le paquet `pdf` n'embarque pas les OTF d'Inter.
///
/// Montserrat Bold (dénomination) et Dancing Script (devise) sont chargées comme Liberation, depuis les OTF/TTF de l'application : même police à
/// l'écran et sur le PDF.
class PolicesPdf {
  PolicesPdf(this.sans, this.gras, this.italique, this.mono, this.monoGras, this.titre, this.devise);
  final pw.Font sans, gras, italique, mono, monoGras, titre, devise;

  static Future<PolicesPdf> charger() async {
    Future<pw.Font> f(String n) async =>
        pw.Font.ttf(await rootBundle.load('assets/polices/pdf/$n.ttf'));
    return PolicesPdf(
        await f('LiberationSans-Regular'),
        await f('LiberationSans-Bold'),
        await f('LiberationSans-Italic'),
        await f('LiberationMono-Regular'),
        await f('LiberationMono-Bold'),
        pw.Font.ttf(await rootBundle.load('assets/polices/Montserrat-Bold.ttf')),
        pw.Font.ttf(await rootBundle.load('assets/polices/DancingScript-Regular.ttf')));
  }
}

const _mm = PdfPageFormat.mm;

/// Les lignes « cadre » consécutives du ticket de caisse forment UN cadre bordé ; les autres suivent une à une.
List<pw.Widget> _regrouperCadre(List<LigneTicket> lignes, pw.Widget Function(LigneTicket) ligne) {
  final out = <pw.Widget>[];
  final cadre = <LigneTicket>[];
  void vider() {
    if (cadre.isEmpty) return;
    out.add(pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 4),
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.6)),
        child: pw.Column(children: [for (final c in cadre) ligne(c)])));
    cadre.clear();
  }

  for (var i = 0; i < lignes.length; i++) {
    final l = lignes[i];
    if (l.style == StyleLigne.cadre || l.style == StyleLigne.cadreTitre) {
      cadre.add(l);
    } else if (l.style == StyleLigne.qr) {
      // Le bloc fiscal du modèle de la clinique : le QR code à gauche, les lignes « MECeF … » qui le suivent à droite.
      vider();
      final fiscales = <LigneTicket>[];
      while (i + 1 < lignes.length && lignes[i + 1].style == StyleLigne.fiscal) {
        fiscales.add(lignes[++i]);
      }
      out.add(fiscales.isEmpty
          ? ligne(l)
          : pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 2),
              child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                _qrPdf(l.gauche, 22 * _mm),
                pw.SizedBox(width: 4),
                pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, mainAxisSize: pw.MainAxisSize.min, children: [for (final f in fiscales) ligne(f)])),
              ])));
    } else if (l.style == StyleLigne.paireCadre) {
      // Le cadre des parts : les paires consécutives forment un tableau bordé à deux colonnes.
      vider();
      final parts = [l];
      while (i + 1 < lignes.length && lignes[i + 1].style == StyleLigne.paireCadre) {
        parts.add(lignes[++i]);
      }
      out.add(pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Table(border: pw.TableBorder.all(width: 0.6), children: [
            for (final p in parts)
              pw.TableRow(children: [
                pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2), child: ligne(LigneTicket.texte(p.gauche, style: StyleLigne.lettres))),
                pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2), child: ligne(LigneTicket.texte(p.droite ?? '', style: StyleLigne.fin))),
              ]),
          ])));
    } else {
      vider();
      out.add(ligne(l));
    }
  }
  vider();
  return out;
}

/// Rouleau 80 mm : largeur fixe, hauteur selon le contenu (les imprimantes thermiques coupent au bout). [largeurMm] : la largeur du papier de l'imprimante de
/// caisse réglée par la clinique (E3762), 80 mm par défaut.
Future<Uint8List> pdfTicket(EntreeTicket e, String reference, PolicesPdf p,
    {bool compresser = true, IdentiteImprimee? identite, int largeurMm = imprimanteLargeurDefautMm}) async {
  identite ??= IdentiteImprimee.semence;
  final doc = pw.Document(
      compress: compresser,
      title: 'Ticket $reference',
      author: identite.nom);
  final lignes = lignesTicketCaisse(e, identite: identite);
  // Le logo de la clinique, s'il existe dans son identité ; un logo illisible n'empêche jamais le ticket de sortir.
  pw.MemoryImage? logoTicket;
  if (identite.logo.trim().isNotEmpty) {
    try {
      logoTicket = pw.MemoryImage((await rootBundle.load(LogoClinique.assetImpression)).buffer.asUint8List());
    } catch (_) {
      logoTicket = null;
    }
  }
  pw.Widget ligne(LigneTicket l) {
    if (l.estTableau) {
      final c = l.cellules!;
      final s = pw.TextStyle(font: l.gras ? p.gras : p.sans, fontSize: 6.5);
      return pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(flex: 5, child: pw.Text(c[0], style: s)),
        pw.Expanded(flex: 1, child: pw.Text(c[1], textAlign: pw.TextAlign.right, style: s)),
        pw.Expanded(flex: 2, child: pw.Text(c[2], textAlign: pw.TextAlign.right, style: s)),
        pw.Expanded(flex: 2, child: pw.Text(c[3], textAlign: pw.TextAlign.right, style: s)),
      ]);
    }
    if (l.style == StyleLigne.fiscal) return pw.Text(l.gauche, style: pw.TextStyle(font: p.mono, fontSize: 6.5));
    // Le modèle du ticket de la clinique (06/12/2026).
    if (l.style == StyleLigne.grandTitre) {
      return pw.Padding(padding: const pw.EdgeInsets.only(top: 3), child: pw.Text(l.gauche, textAlign: pw.TextAlign.center, style: pw.TextStyle(font: p.gras, fontSize: 12, letterSpacing: 1)));
    }
    if (l.style == StyleLigne.designation) return pw.Text(l.gauche, style: pw.TextStyle(font: p.gras, fontSize: 6.5));
    if (l.style == StyleLigne.filet) return pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2), child: pw.Divider(height: 0.5, thickness: 0.4));
    if (l.style == StyleLigne.arrete) {
      return pw.Padding(
          padding: const pw.EdgeInsets.only(top: 3), child: pw.Text(l.gauche, style: pw.TextStyle(font: p.italique, fontSize: 6.5, decoration: pw.TextDecoration.underline)));
    }
    if (l.style == StyleLigne.pied) {
      return pw.Padding(padding: const pw.EdgeInsets.only(top: 5), child: pw.Text(l.gauche, textAlign: pw.TextAlign.center, style: pw.TextStyle(font: p.italique, fontSize: 7.5)));
    }
    if (l.style == StyleLigne.duplicata) {
      return pw.Center(
          child: pw.Container(
              margin: const pw.EdgeInsets.symmetric(vertical: 2),
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.6)),
              child: pw.Text(l.gauche, style: pw.TextStyle(font: p.gras, fontSize: 8, letterSpacing: 2))));
    }
    // La cellule de droite du cadre des parts : le montant, en gras, à droite.
    if (l.style == StyleLigne.fin) return pw.Text(l.gauche, textAlign: pw.TextAlign.right, style: pw.TextStyle(font: p.gras, fontSize: 6.5));
    if (l.style == StyleLigne.qr) return pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 3), child: _qrPdf(l.gauche, 26 * _mm)));
    if (l.style == StyleLigne.entete) return pw.Padding(padding: const pw.EdgeInsets.only(left: 2), child: pw.Text(l.gauche, style: pw.TextStyle(font: p.sans, fontSize: 6.5)));
    if (l.style == StyleLigne.cadre || l.style == StyleLigne.cadreTitre) {
      return pw.Text(l.gauche,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(font: l.style == StyleLigne.cadreTitre ? p.gras : p.sans, fontSize: l.style == StyleLigne.cadreTitre ? 8.5 : 6.5));
    }
    if (l.estPaire) {
      final s = pw.TextStyle(font: l.gras ? p.gras : p.sans, fontSize: 6.5);
      return pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Flexible(child: pw.Text(l.gauche, style: s)),
            pw.SizedBox(width: 6),
            pw.Text(l.droite!, style: s),
          ]);
    }
    final gras = l.style == StyleLigne.titre ||
        l.style == StyleLigne.centreGras ||
        l.style == StyleLigne.lettres;
    final centre = l.style == StyleLigne.titre ||
        l.style == StyleLigne.centre ||
        l.style == StyleLigne.centreGras;
    return pw.Text(l.gauche,
        textAlign: centre ? pw.TextAlign.center : pw.TextAlign.left,
        style: pw.TextStyle(
            font: gras ? p.gras : p.sans,
            fontSize: l.style == StyleLigne.titre
                ? 10
                : (l.style == StyleLigne.centre ? 6 : 6.5)));
  }

  // Les marges du ticket (Configuration v2, 07/12/2026) : réglage « Ticket 80 mm » du papier à en-tête, graine = 4 mm.
  final papier = PapierClinique.de(formatTicket80);
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat(largeurMm * _mm, double.infinity,
        marginLeft: papier.margeGauche * _mm, marginRight: papier.margeDroite * _mm, marginTop: papier.margeHaut * _mm, marginBottom: papier.margeBas * _mm),
    build: (_) =>
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      if (logoTicket != null) pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: pw.Image(logoTicket, width: 14 * _mm, height: 14 * _mm, fit: pw.BoxFit.contain))),
      ..._regrouperCadre(lignes, ligne),
      pw.SizedBox(height: 3),
      pw.Text('Réf. $reference',
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(font: p.mono, fontSize: 5)),
    ]),
  ));
  return doc.save();
}

/// A4 : en-tête légal, titre, filtres, tableaux (total refait), signatures, pied normalisé répété sur chaque page.
/// Une LIGNE de texte riche au PDF : taille selon le type (titre 1 à 3, texte), puce ou numéro en tête, retrait, alignement, gras / italique / souligné / barré par passage.
/// Le gabarit officiel n'a qu'une famille de caractères : gras et italique ensemble prennent le gras.
pw.Widget _ligneRichePdf(LigneRiche l, PolicesPdf p, pw.TextStyle Function(double, {pw.Font? f}) s) {
  final taille = l.type == TypeLigneRiche.titre ? (l.niveau == 1 ? 11.0 : (l.niveau == 2 ? 9.5 : 8.5)) : 8.0;
  final tete = switch (l.type) {
    TypeLigneRiche.puce => '•  ',
    TypeLigneRiche.numero => '${l.numero}.  ',
    TypeLigneRiche.citation => '«  ',
    _ => '',
  };
  pw.TextSpan passage(PassageRiche x) {
    final f = (l.type == TypeLigneRiche.titre || x.gras) ? p.gras : ((x.italique || l.type == TypeLigneRiche.citation) ? p.italique : null);
    final deco = [if (x.souligne || x.lien != null) pw.TextDecoration.underline, if (x.barre) pw.TextDecoration.lineThrough];
    return pw.TextSpan(
        text: x.texte,
        style: s(taille, f: f).copyWith(decoration: deco.isEmpty ? null : pw.TextDecoration.combine(deco)));
  }

  final align = switch (l.alignement) { 'centre' => pw.TextAlign.center, 'droite' => pw.TextAlign.right, 'justifie' => pw.TextAlign.justify, _ => pw.TextAlign.left };
  return pw.Padding(
      padding: pw.EdgeInsets.only(left: l.retrait * 14.0 + (tete.isEmpty ? 0 : 8), bottom: l.type == TypeLigneRiche.titre ? 3 : 1.5, top: l.type == TypeLigneRiche.titre ? 3 : 0),
      child: pw.RichText(
          textAlign: align,
          text: pw.TextSpan(style: s(taille), children: [
            if (tete.isNotEmpty) pw.TextSpan(text: tete, style: s(taille)),
            if (l.passages.isEmpty) pw.TextSpan(text: ' ', style: s(taille)),
            for (final x in l.passages) passage(x),
          ])));
}

/// Le dessin vectoriel au PDF : les MÊMES primitives (millimètres, origine en haut à gauche) que l'aperçu ; les textes sont posés par des widgets, les traits par le canevas.
pw.Widget _dessinPdf(BlocDessin b, PolicesPdf p) {
  const m = PdfPageFormat.mm;
  final h = b.hauteurMm * m;
  PdfColor gris(double g) => PdfColor(g, g, g);
  return pw.SizedBox(
      width: b.largeurMm * m,
      height: h,
      child: pw.Stack(children: [
        pw.CustomPaint(
            size: PdfPoint(b.largeurMm * m, h),
            painter: (canvas, size) {
              for (final q in b.primitives) {
                switch (q) {
                  case TraitD():
                    canvas
                      ..setStrokeColor(gris(q.gris))
                      ..setLineWidth(q.epaisseur * m);
                    if (q.tirets) canvas.setLineDashPattern([1.2 * m, 1.2 * m]);
                    canvas
                      ..drawLine(q.x1 * m, h - q.y1 * m, q.x2 * m, h - q.y2 * m)
                      ..strokePath();
                    if (q.tirets) canvas.setLineDashPattern();
                  case RectD():
                    if (q.remplissage != null) {
                      canvas
                        ..setFillColor(gris(q.remplissage!))
                        ..drawRect(q.x * m, h - (q.y + q.h) * m, q.l * m, q.h * m)
                        ..fillPath();
                    }
                    canvas
                      ..setStrokeColor(PdfColors.black)
                      ..setLineWidth(q.epaisseur * m)
                      ..drawRect(q.x * m, h - (q.y + q.h) * m, q.l * m, q.h * m)
                      ..strokePath();
                  case CercleD():
                    canvas
                      ..setStrokeColor(PdfColors.black)
                      ..setFillColor(PdfColors.black)
                      ..setLineWidth(q.epaisseur * m)
                      ..drawEllipse(q.x * m, h - q.y * m, q.r * m, q.r * m);
                    if (q.plein) {
                      canvas.fillPath();
                    } else {
                      canvas.strokePath();
                    }
                  case CroixD():
                    canvas
                      ..setStrokeColor(PdfColors.black)
                      ..setLineWidth(q.epaisseur * m)
                      ..drawLine((q.x - q.t) * m, h - (q.y - q.t) * m, (q.x + q.t) * m, h - (q.y + q.t) * m)
                      ..drawLine((q.x - q.t) * m, h - (q.y + q.t) * m, (q.x + q.t) * m, h - (q.y - q.t) * m)
                      ..strokePath();
                  case TexteD():
                    break;
                }
              }
            }),
        for (final q in b.primitives.whereType<TexteD>())
          pw.Positioned(
              left: q.centre ? q.x * m - 60 * m : q.x * m,
              top: q.y * m - q.taille * 0.62,
              child: q.centre
                  ? pw.SizedBox(width: 120 * m, child: pw.Text(q.texte, textAlign: pw.TextAlign.center, style: pw.TextStyle(font: q.gras ? p.gras : p.sans, fontSize: q.taille)))
                  : pw.Text(q.texte, style: pw.TextStyle(font: q.gras ? p.gras : p.sans, fontSize: q.taille))),
      ]));
}

/// Un intertitre (ou libellé) solidaire et le bloc court qui le suit : posés ensemble dans un `Inseparable`, ils ne se séparent pas d'une page à l'autre.
class _GroupeSolidaire {
  _GroupeSolidaire(this.blocs, {this.tete});
  final List<BlocPiece> blocs;

  /// Tableau long : nombre de lignes qui restent avec l'intertitre ; le reste du tableau suit, en morceau, sans être enfermé dans le groupe.
  final int? tete;
}

/// Regroupe chaque suite de `BlocTexte(solidaire: true)` avec le bloc qui la suit, SI ce bloc est court (un paragraphe de 500 caractères au plus, un tableau de 8 lignes au plus) ;
/// un bloc plus haut qu'une page ne se pose jamais dans un groupe insécable (la mise en page échouerait) : un tableau long est coupé, seules l'en-tête et trois lignes restent avec l'intertitre.
List<Object> _grouperSolidaires(List<BlocPiece> blocs) {
  final sortie = <Object>[];
  var i = 0;
  while (i < blocs.length) {
    if (blocs[i] is BlocTexte && (blocs[i] as BlocTexte).solidaire) {
      var j = i;
      while (j < blocs.length && blocs[j] is BlocTexte && (blocs[j] as BlocTexte).solidaire) {
        j++;
      }
      final suivant = j < blocs.length ? blocs[j] : null;
      final court = suivant is BlocTexte
          ? suivant.texte.length <= 500
          : (suivant is BlocTableau ? suivant.tableau.lignes.length <= 8 : false);
      if (court) {
        sortie.add(_GroupeSolidaire([...blocs.sublist(i, j), suivant!]));
        i = j + 1;
        continue;
      }
      // Tableau long : l'intertitre reste avec l'en-tête et les trois premières lignes ; la suite du tableau vient en morceau.
      if (suivant is BlocTableau && suivant.tableau.lignes.length > 8) {
        sortie.add(_GroupeSolidaire([...blocs.sublist(i, j), suivant], tete: 3));
        i = j + 1;
        continue;
      }
    }
    sortie.add(blocs[i]);
    i++;
  }
  return sortie;
}

/// Le formulaire imprimé au PDF : la MÊME description que l'aperçu (cellules bordées, cases, pointillés, groupe à cellule haute). Les rangées sont des TABLEAUX à une ligne
/// (la hauteur d'une rangée est celle de sa plus haute cellule, sans `stretch` : une rangée « étirée » n'a pas de hauteur finie dans une page qui se découpe).
pw.Widget _formulairePdf(BlocFormulaire b, PolicesPdf p) {
  final trait = pw.BorderSide(width: 0.6);
  pw.TextStyle st({bool gras = false, bool italique = false}) => pw.TextStyle(font: gras ? p.gras : (italique ? p.italique : p.sans), fontSize: 7.5);
  pw.Widget part(PartForm x, [double? t]) => switch (x) {
        TxtForm() => pw.Text(x.texte, style: st(gras: x.gras, italique: x.italique).copyWith(fontSize: t)),
        CaseForm() => pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
            if (!x.apres && x.libelle.isNotEmpty) pw.Text('${x.libelle} ', style: st().copyWith(fontSize: t)),
            pw.Container(
                width: 9,
                height: 9,
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.6)),
                child: x.cochee ? pw.Text('X', style: st(gras: true)) : null),
            if (!x.apres) pw.SizedBox(width: 6),
            if (x.apres && x.libelle.isNotEmpty) pw.Text(' ${x.libelle}', style: st().copyWith(fontSize: t)),
          ]),
        PointsForm() => x.valeur.trim().isEmpty ? pw.Text(pointillesForm(x.largeurMm), style: st()) : pw.Text(x.valeur, style: st().copyWith(decoration: pw.TextDecoration.underline)),
      };
  pw.Widget contenu(CelluleForm c) => pw.Container(
      constraints: pw.BoxConstraints(minHeight: c.hauteurMm * PdfPageFormat.mm),
      padding: pw.EdgeInsets.symmetric(horizontal: 3, vertical: b.serre ? 0.6 : 2),
      child: pw.Column(crossAxisAlignment: c.centre ? pw.CrossAxisAlignment.center : pw.CrossAxisAlignment.start, children: [
        for (final l in c.lignes) pw.Wrap(alignment: c.centre ? pw.WrapAlignment.center : pw.WrapAlignment.start, crossAxisAlignment: pw.WrapCrossAlignment.center, children: [for (final x in l) part(x, c.taille)]),
      ]));
  pw.Widget rangee(RangeeForm r) => pw.Table(
      columnWidths: {for (var i = 0; i < r.cellules.length; i++) i: pw.FlexColumnWidth(r.cellules[i].flex.toDouble())},
      border: pw.TableBorder(verticalInside: trait),
      children: [pw.TableRow(children: [for (final c in r.cellules) contenu(c)])]);
  pw.Widget filet() => pw.Container(height: 0.6, color: PdfColors.black);
  pw.Widget ligne(LigneFormulaire l) => switch (l) {
        RangeeForm() => rangee(l),
        GroupeForm() => pw.Table(
            columnWidths: l.avant == null
                ? {0: pw.FlexColumnWidth(l.flexGauche.toDouble()), 1: pw.FlexColumnWidth(l.flexDroite.toDouble())}
                : {0: pw.FlexColumnWidth(l.flexAvant.toDouble()), 1: pw.FlexColumnWidth(l.flexGauche.toDouble()), 2: pw.FlexColumnWidth(l.flexDroite.toDouble())},
            border: pw.TableBorder(verticalInside: trait),
            children: [
              pw.TableRow(children: [
                if (l.avant != null) contenu(l.avant!),
                pw.Column(children: [
                  for (var i = 0; i < l.gauche.length; i++) ...[if (i > 0) filet(), rangee(l.gauche[i])]
                ]),
                contenu(l.droite),
              ])
            ]),
      };
  return pw.Container(
      decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.6)),
      child: pw.Column(children: [
        for (var i = 0; i < b.lignes.length; i++) ...[if (i > 0) filet(), ligne(b.lignes[i])]
      ]));
}

Future<Uint8List> pdfA4(PieceA4 x, PolicesPdf p,
    {bool compresser = true}) async {
  final doc = pw.Document(
      compress: compresser,
      title: x.titre,
      author: x.identiteImprimee.nom,
      subject: x.reference);
  final i = x.identiteImprimee;
  pw.TextStyle s(double t, {pw.Font? f}) =>
      pw.TextStyle(font: f ?? p.sans, fontSize: t);
  final logo = pw.MemoryImage(
      (await rootBundle.load(LogoClinique.assetImpression)).buffer.asUint8List());
  final e = EnteteTroisZones.depuis(i);
  PdfColor couleur(Color c) => PdfColor.fromInt(c.toARGB32());
  final coeur = couleur(JetonsShell.coeur500), sante = couleur(JetonsShell.sante600);

  // L'en-tête légal en trois zones : le MÊME modèle (EnteteTroisZones) que la feuille de l'écran et l'aperçu de cfg-branding.
  pw.Widget entete() => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 3),
            child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
              pw.Expanded(
                  flex: (EnteteTroisZones.partGauche * 100).round(),
                  child: pw.Column(children: [
                    pw.Image(logo,
                        width: EnteteTroisZones.logoCm * 10 * _mm,
                        height: EnteteTroisZones.logoCm * 10 * _mm,
                        fit: pw.BoxFit.contain),
                    if (e.devise.isNotEmpty)
                      pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 3),
                          child: pw.Text(e.devise,
                              textAlign: pw.TextAlign.center,
                              style: pw.TextStyle(font: p.devise, fontSize: 9, color: coeur))),
                  ])),
              pw.Expanded(
                  flex: 100 - (EnteteTroisZones.partGauche * 100).round() - (EnteteTroisZones.partDroite * 100).round(),
                  child: pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 6),
                      child: pw.Column(children: [
                        // Le moteur PDF ignore l'espace insécable : la coupure est posée à la main, avant les guillemets.
                        pw.Text(e.denomination.replaceFirst(RegExp(r'\s+(?=«)'), '\n'),
                            textAlign: pw.TextAlign.center,
                            style: pw.TextStyle(font: p.titre, fontSize: 14.5, color: coeur)),
                        if (e.sousTitre.isNotEmpty)
                          pw.Padding(
                              padding: const pw.EdgeInsets.only(top: 2),
                              child: pw.Text(e.sousTitre,
                                  textAlign: pw.TextAlign.center,
                                  style: pw.TextStyle(font: p.gras, fontSize: 7.5, letterSpacing: 0.3, color: couleur(JetonsShell.anthracite900)))),
                      ]))),
              pw.Expanded(
                  flex: (EnteteTroisZones.partDroite * 100).round(),
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                    for (final l in e.lignesDroite)
                      pw.Text(l,
                          textAlign: pw.TextAlign.right,
                          style: s(6.8, f: l.startsWith('IFU') ? p.gras : null)),
                  ])),
            ])),
        pw.SizedBox(height: 3),
        pw.Container(height: EnteteTroisZones.filetPx, color: coeur),
        pw.SizedBox(height: EnteteTroisZones.interFiletPx),
        pw.Container(height: EnteteTroisZones.filetPx, color: sante),
      ]);

  // La liasse fiscale : en-tête du formulaire (ministère, cabinet, QR du code de dépôt), date de dépôt, dénomination, IFU ; pied de la Direction Générale des Impôts et « n / N ».
  pw.Widget enteteLiasse(EnteteLiasse l) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(flex: 4, child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [for (final t in EnteteLiasse.ministere) pw.Text(t, style: s(8.5, f: p.gras))])),
          pw.Expanded(flex: 3, child: pw.Column(children: [for (var i = 0; i < EnteteLiasse.cabinet.length; i++) pw.Text(EnteteLiasse.cabinet[i], style: s(7, f: i == 2 ? p.gras : null))])),
          pw.Expanded(
              flex: 3,
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                _qrPdf(l.code, 18 * _mm),
                pw.Text('CODE : ${l.code}', style: s(7, f: p.gras)),
              ])),
        ]),
        pw.SizedBox(height: 10),
        for (final (a, b) in l.lignes)
          pw.Padding(padding: const pw.EdgeInsets.only(bottom: 1), child: pw.Row(children: [pw.SizedBox(width: 42 * _mm, child: pw.Text(a, style: s(8, f: p.gras))), pw.Text(b, style: s(8))])),
      ]);

  pw.Widget piedLiasse(pw.Context c) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Expanded(child: pw.Center(child: pw.Text(EnteteLiasse.pied, style: s(6.5, f: p.gras)))),
        pw.Text('${c.pageNumber}/${c.pagesCount}', style: s(6.5, f: p.gras)),
      ]);

  pw.Widget pied(pw.Context c) => pw.Container(
        padding: const pw.EdgeInsets.only(top: 6),
        decoration: const pw.BoxDecoration(
            border: pw.Border(
                top: pw.BorderSide(color: PdfColors.grey500, width: 0.5))),
        child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(e.piedLegal, style: s(6)),
                    pw.Text(
                        'Document généré par ${x.utilisateur} le ${dateHeure(x.edite)}',
                        style: s(6)),
                  ]),
              pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('Réf. document : ${x.reference}',
                        style: s(6, f: p.mono)),
                    pw.Text(
                        'Page ${c.pageNumber} / ${c.pagesCount} — ${e.editeDepuis}',
                        style: s(6)),
                  ]),
            ]),
      );

  /// Règle unique des tableaux (identique à l'aperçu, `FeuilleA4._tableau`) : rangée de hauteur commune, texte aligné EN HAUT, bordures du tableau.
  /// Un tableau, ou un MORCEAU de tableau (`debut` à `fin`, lignes de données) : le pied de totaux n'est posé qu'avec le dernier morceau, la suite n'a pas d'en-tête (`entete: false`), et les largeurs de colonnes
  /// viennent de TOUTES les lignes (jamais de celles du morceau) pour que les morceaux s'alignent d'une page à l'autre.
  pw.Widget tableau(TableauEtat t, {int? debut, int? fin, bool entete = true}) {
    final pi = t.pied;
    final lignes = t.cellules.toList();
    final morceau = debut != null || fin != null;
    final a = debut ?? 0, b = fin ?? lignes.length;
    final poids = <int, pw.TableColumnWidth>{
      if (morceau)
        for (var i = 0; i < t.colonnes.length; i++)
          i: pw.FlexColumnWidth([
            t.colonnes[i].libelle.length,
            for (final l in lignes) if (i < l.length) l[i].length,
          ].reduce((x, y) => x > y ? x : y).clamp(6, 70).toDouble()),
    };
    return pw.TableHelper.fromTextArray(
      headers: entete ? [for (final c in t.colonnes) c.libelle] : null,
      headerCount: entete ? 1 : 0,
      columnWidths: morceau ? poids : null,
      data: [...lignes.sublist(a, b), if (pi != null && b >= lignes.length) pi],
      headerStyle: s(7.5, f: p.gras),
      cellStyle: s(7.5),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      border: pw.TableBorder.all(color: PdfColors.grey500, width: 0.4),
      cellAlignments: {
        for (var i = 0; i < t.colonnes.length; i++)
          i: t.colonnes[i].droite
              ? pw.Alignment.topRight
              : pw.Alignment.topLeft
      },
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
    );
  }

  // L'EN-TÊTE D'UNE FACTURE (modèle de facture adressée à l'assureur, 10/12/2026) : le même que l'aperçu (`FeuilleA4._enteteFacture`).
  pw.Widget enteteFacture(BlocEnteteFacture b) {
    pw.Widget cadre(CadreFacture c) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 6),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600, width: 0.6)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              color: PdfColors.black,
              child: pw.Text(c.titre.toUpperCase(), style: pw.TextStyle(font: p.gras, fontSize: 8, color: PdfColors.white))),
          pw.Padding(
              padding: const pw.EdgeInsets.fromLTRB(6, 3, 6, 4),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                if (c.lignes.isEmpty) pw.Text(' ', style: s(8)),
                for (final (i, l) in c.lignes.indexed) pw.Text(l, style: s(8, f: i == 0 ? p.gras : null)),
              ])),
        ]));
    final m = b.mecef;
    return pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('OPERATEUR : ${b.operateur}', style: s(8, f: p.gras)),
        pw.SizedBox(height: 3),
        if (m != null)
          pw.Container(
              padding: const pw.EdgeInsets.all(4),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600, width: 0.6)),
              child: pw.Stack(children: [
                if (m.echantillon)
                  pw.Positioned.fill(
                      child: pw.Center(
                          child: pw.Text('ÉCHANTILLON — SANS VALEUR FISCALE',
                              textAlign: pw.TextAlign.center, style: pw.TextStyle(font: p.gras, fontSize: 9, color: const PdfColor(0.97, 0.87, 0.87))))),
                pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  _qrPdf(m.qr, 20 * PdfPageFormat.mm),
                  pw.SizedBox(width: 6),
                  pw.Expanded(
                      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Center(child: pw.Text('CODE MECeF/DGI', style: s(7.5))),
                    pw.Center(child: pw.Text(m.code, style: s(7.5, f: p.gras))),
                    for (final l in m.lignes) pw.Text(l, style: s(7)),
                  ])),
                ]),
              ]))
        else if (b.avertissement != null)
          pw.Container(
              padding: const pw.EdgeInsets.all(4),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.red800, width: 0.6)),
              child: pw.Text(b.avertissement!, style: pw.TextStyle(font: p.gras, fontSize: 7.5, color: PdfColors.red800))),
      ])),
      pw.SizedBox(width: 18),
      pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Text('DATE : ${b.date}', style: s(8, f: p.gras)),
        pw.SizedBox(height: 3),
        for (final c in b.cadres) cadre(c),
      ])),
    ]);
  }

  // Un bloc SIMPLE posé dans une colonne ([BlocColonnes]) : texte ou tableau (un tableau de colonne est court, il ne se coupe pas).
  pw.Widget blocDeColonne(BlocPiece b) => switch (b) {
        BlocTexte() => pw.Text(b.texte, style: s(8, f: b.gras ? p.gras : (b.italique ? p.italique : null))),
        BlocTableau() => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
            if (b.titre != null) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: pw.Text(b.titre!.toUpperCase(), style: s(8, f: p.gras))),
            tableau(b.tableau),
          ]),
        BlocEnteteFacture() => enteteFacture(b),
        // Une colonne ne s'imbrique pas dans une colonne.
        _ => pw.SizedBox(),
      };

  pw.Widget colonnesPdf(BlocColonnes b) => pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
            flex: b.flexGauche,
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              for (final x in b.gauche) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 4), child: blocDeColonne(x)),
            ])),
        pw.SizedBox(width: 18),
        pw.Expanded(
            flex: b.flexDroite,
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              for (final x in b.droite) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 4), child: blocDeColonne(x)),
            ])),
      ]);

  // LE PAPIER DU FORMAT (Configuration v2, 07/12/2026) : marges, en-tête, pied et filigrane réglés à « Papier à en-tête officiel » (paramètre daté), graine = 12 mm.
  final papier = PapierClinique.de(x.paysage ? formatA4Paysage : formatA4Portrait);
  final filigrane = (x.filigrane ?? '').trim().isNotEmpty ? x.filigrane!.trim() : papier.filigrane.trim();
  doc.addPage(pw.MultiPage(
    // Le moteur refuse par défaut un état de plus de 20 pages (PdfTooBigPageException) : un grand livre d'exploitation réelle les dépasse. 500 pages couvrent
    // largement l'usage ; au-delà, c'est une erreur de mise en page qui doit se voir, pas un état qu'on imprime.
    maxPages: 500,
    pageTheme: pw.PageTheme(
        pageFormat: (x.paysage ? PdfPageFormat.a4.landscape : PdfPageFormat.a4).copyWith(
            marginLeft: papier.margeGauche * _mm,
            marginRight: papier.margeDroite * _mm,
            marginTop: papier.margeHaut * _mm,
            marginBottom: papier.margeBas * _mm),
        buildBackground: filigrane.isEmpty ? null : (_) => filigranePdf(filigrane, p)),
    header: (c) => x.liasse != null ? enteteLiasse(x.liasse!) : (c.pageNumber == 1 && papier.entete ? entete() : pw.SizedBox()),
    footer: x.liasse != null ? piedLiasse : (papier.pied ? pied : (_) => pw.SizedBox()),
    build: (_) => [
      pw.SizedBox(height: 12),
      for (final b in x.blocsAvantTitre) ...[blocDeColonne(b), pw.SizedBox(height: 8)],
      if (x.liasse != null)
        pw.Center(child: pw.Text(x.titre.toUpperCase(), style: s(11, f: p.gras)))
      else
      pw.Center(
          child: pw.Container(
              padding: const pw.EdgeInsets.only(bottom: 3, left: 18, right: 18),
              decoration: pw.BoxDecoration(
                  border: pw.Border(
                      bottom: pw.BorderSide(color: sante, width: 1.5))),
              child: pw.Text(x.titre.toUpperCase(), style: s(12, f: p.gras)))),
      if (x.sousTitre != null)
        pw.Center(child: pw.Text(x.sousTitre!, style: s(8))),
      pw.SizedBox(height: 10),
      if (x.filtres.isNotEmpty)
        pw.Container(
            padding: const pw.EdgeInsets.all(6),
            margin: const pw.EdgeInsets.only(bottom: 10),
            decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey500, width: 0.5)),
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('FILTRES APPLIQUÉS À CET ÉTAT',
                      style: s(7, f: p.gras)),
                  for (final f in x.filtres)
                    pw.Text('${f.$1} : ${f.$2}', style: s(7.5)),
                  pw.Text(
                      'L’état ne porte que les enregistrements retenus par ces filtres.',
                      style: s(7, f: p.italique)),
                ])),
      if (x.cartouche.isNotEmpty)
        pw.Container(
            padding: const pw.EdgeInsets.all(6),
            margin: const pw.EdgeInsets.only(bottom: 10),
            decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey500, width: 0.5)),
            child: pw.Wrap(spacing: 16, runSpacing: 2, children: [
              for (final c in x.cartouche)
                pw.SizedBox(
                    width: 230,
                    child: pw.Text('${c.$1} : ${c.$2}', style: s(7.5))),
            ])),
      for (final it in _grouperSolidaires(x.blocs)) ...[
        if (it is _GroupeSolidaire) ...[
          // Un intertitre et le bloc COURT qui le suit se posent dans un `Inseparable` : le groupe passe tout entier à la page suivante plutôt que de laisser le titre seul en bas
          // (un simple `Container` ne suffit pas : il transmet « peut se couper » à son contenu).
          pw.Inseparable(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            for (final g in it.blocs)
              if (g is BlocTexte)
                pw.Text(g.texte, style: s(8, f: g.gras ? p.gras : (g.italique ? p.italique : null)))
              else if (g is BlocTableau) ...[
                if (g.titre != null) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: pw.Text(g.titre!.toUpperCase(), style: s(8, f: p.gras))),
                tableau(g.tableau, debut: it.tete == null ? null : 0, fin: it.tete),
              ],
          ])),
          if (it.tete != null) tableau((it.blocs.last as BlocTableau).tableau, debut: it.tete, fin: (it.blocs.last as BlocTableau).tableau.lignes.length, entete: false),
          pw.SizedBox(height: 10),
        ] else
        for (final b in [it as BlocPiece]) ...[
        // Le tableau est posé DIRECTEMENT dans la liste de `MultiPage` (jamais dans une `Column` : un widget non « spanning » ne se coupe pas entre deux pages,
        // et un tableau plus haut qu'une page — grand livre, plan comptable, état de stock — faisait tourner la mise en page jusqu'à la limite de pages).
        ...switch (b) {
          BlocTableau() => [
              if (b.titre != null)
                pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: pw.Text(b.titre!.toUpperCase(), style: s(8, f: p.gras))),
              tableau(b.tableau),
            ],
          BlocTexte() => [
              pw.Text(b.texte, style: s(8, f: b.gras ? p.gras : (b.italique ? p.italique : null))),
            ],
          BlocRiche() => [
              for (final l in b.lignes) _ligneRichePdf(l, p, s),
            ],
          SautDePage() => [pw.NewPage()],
          BlocDessin() => [_dessinPdf(b, p)],
          BlocFormulaire() => [_formulairePdf(b, p)],
          BlocCadreFiscal() => [
              pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600, width: 0.6, style: pw.BorderStyle.dashed)),
                  child: pw.Stack(alignment: pw.Alignment.center, children: [
                    if (b.echantillon)
                      pw.Positioned.fill(
                          child: pw.Center(
                              child: pw.Text('ÉCHANTILLON —\nSANS VALEUR FISCALE',
                                  textAlign: pw.TextAlign.center,
                                  style: pw.TextStyle(font: p.gras, fontSize: 18, color: const PdfColor(0.97, 0.87, 0.87))))),
                    pw.Column(children: [
                      pw.Text(b.titre, style: s(9, f: p.gras)),
                      for (final l in b.lignes) pw.Text(l, textAlign: pw.TextAlign.center, style: s(8.5)),
                      pw.SizedBox(height: 2),
                      _qrPdf(b.qr, 28 * PdfPageFormat.mm),
                      pw.SizedBox(height: 4),
                      if (b.contenuQr != null) pw.Text(b.contenuQr!, textAlign: pw.TextAlign.center, style: s(7)),
                      if (b.pied != null) pw.Text(b.pied!, textAlign: pw.TextAlign.center, style: s(8.5)),
                    ]),
                  ])),
            ],
          BlocEnteteFacture() => [enteteFacture(b)],
          BlocColonnes() => [colonnesPdf(b)],
          BlocQr() => [
              _qrPdf(b.texte, b.coteMm * PdfPageFormat.mm),
              if (b.legende != null) pw.Padding(padding: const pw.EdgeInsets.only(top: 3), child: pw.Text(b.legende!, style: s(7, f: p.italique))),
            ],
        },
        pw.SizedBox(height: 10),
      ],
      ],
      if (x.lieuDate)
        pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(IdentiteClinique.faitA(dateLong(x.edite)),
                style: s(8, f: p.italique))),
      if (x.signatures.isNotEmpty)
        pw.Padding(
            padding: const pw.EdgeInsets.only(top: 28),
            child: pw.Row(children: [
              for (final g in x.signatures.take(4))
                pw.Expanded(
                    child: pw.Column(children: [
                  pw.Text(g.role, style: s(8, f: p.gras)),
                  pw.SizedBox(height: 32),
                  pw.Container(
                      margin: const pw.EdgeInsets.symmetric(horizontal: 10),
                      height: 0.5,
                      color: PdfColors.grey600),
                  // Le NOM du signataire EN BAS, sous la ligne de signature (Direction, 06/12/2026).
                  if (g.nom != null && g.nom!.trim().isNotEmpty)
                    pw.Padding(padding: const pw.EdgeInsets.only(top: 2), child: pw.Text(g.nom!, textAlign: pw.TextAlign.center, style: s(8, f: p.gras))),
                  pw.Text(g.mention, style: s(6)),
                ])),
            ])),
    ],
  ));
  return doc.save();
}


/// Le FILIGRANE d'une page (Configuration v2, 07/12/2026) : le texte réglé pour le format, en diagonale, gris très clair, derrière le contenu.
pw.Widget filigranePdf(String texte, PolicesPdf p) => pw.Center(
    child: pw.Transform.rotate(
        angle: 0.6,
        child: pw.Text(texte.toUpperCase(), textAlign: pw.TextAlign.center, style: pw.TextStyle(font: p.gras, fontSize: 48, color: const PdfColor(0.9, 0.9, 0.9)))));

/// LE TEST D'IMPRESSION D'UN FORMAT (Configuration v2, 07/12/2026) : une page du format réglé, avec ses marges matérialisées, son en-tête (identité en vigueur), son pied et
/// son filigrane, sans aucune donnée de la clinique autre que l'identité. Sert à vérifier le réglage avant de l'appliquer aux pièces.
Future<Uint8List> pdfTestPapier(String format, PolicesPdf p, {IdentiteImprimee? identite, ReglagePapier? reglage, bool compresser = true}) async {
  final r = reglage ?? PapierClinique.de(format);
  final i = identite ?? IdentiteImprimee.semence;
  final dim = dimensionsPapierMm[format] ?? dimensionsPapierMm[formatA4Portrait]!;
  final doc = pw.Document(compress: compresser, title: 'Test d’impression — ${formatsPapier[format] ?? format}', author: i.nom);
  pw.TextStyle s(double t, {pw.Font? f}) => pw.TextStyle(font: f ?? p.sans, fontSize: t);
  doc.addPage(pw.Page(
      pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat(dim.$1 * _mm, dim.$2 * _mm,
              marginLeft: r.margeGauche * _mm, marginRight: r.margeDroite * _mm, marginTop: r.margeHaut * _mm, marginBottom: r.margeBas * _mm),
          buildBackground: r.filigrane.trim().isEmpty ? null : (_) => filigranePdf(r.filigrane.trim(), p)),
      build: (_) => pw.Container(
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: 0.4, style: pw.BorderStyle.dashed)),
          padding: const pw.EdgeInsets.all(4),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
            if (r.entete) ...[
              pw.Text(i.nom, textAlign: pw.TextAlign.center, style: s(format == formatTicket80 ? 8 : 11, f: p.gras)),
              if (i.activite.isNotEmpty) pw.Text(i.activite, textAlign: pw.TextAlign.center, style: s(7)),
              pw.Divider(color: PdfColors.grey500, thickness: 0.5),
            ],
            pw.SizedBox(height: 6),
            pw.Text('TEST D’IMPRESSION — ${(formatsPapier[format] ?? format).toUpperCase()}', textAlign: pw.TextAlign.center, style: s(9, f: p.gras)),
            pw.SizedBox(height: 4),
            pw.Text('Marges : haut ${r.margeHaut} mm, bas ${r.margeBas} mm, gauche ${r.margeGauche} mm, droite ${r.margeDroite} mm.', style: s(7)),
            pw.Text('En-tête : ${r.entete ? 'oui' : 'non'} · Pied : ${r.pied ? 'oui' : 'non'} · Filigrane : ${r.filigrane.trim().isEmpty ? 'aucun' : r.filigrane.trim()}', style: s(7)),
            pw.Spacer(),
            if (r.pied) ...[
              pw.Divider(color: PdfColors.grey500, thickness: 0.5),
              pw.Text(EnteteTroisZones.depuis(i).piedLegal, textAlign: pw.TextAlign.center, style: s(6)),
            ],
          ]))));
  return doc.save();
}

/// Fiche documentaire PAYSAGE (organigramme) : A4 297 × 210 mm, une page PDF par page de la fiche, MÊMES cotes que l'aperçu (`GabaritFichePaysage`), même
/// scène, mêmes lignes de légende. Le graphe est dessiné en vectoriel : traits et cases, jamais une image.
Future<Uint8List> pdfFichePaysage(FichePaysage x, PolicesPdf p, {bool compresser = true}) async {
  const g = GabaritFichePaysage();
  final doc = pw.Document(compress: compresser, title: x.titre, author: x.identite.nom, subject: x.reference);
  final logo = pw.MemoryImage((await rootBundle.load(LogoClinique.assetImpression)).buffer.asUint8List());
  PdfColor couleur(Color c) => PdfColor.fromInt(c.toARGB32());
  final noir = couleur(JetonsShell.anthracite900),
      bleu = couleur(JetonsShell.sante600),
      bleuFonce = couleur(JetonsShell.sante800),
      bleuClair = couleur(JetonsShell.sante100),
      rouge = couleur(JetonsShell.coeur500),
      gris = couleur(JetonsShell.slate500);
  pw.TextStyle s(double t, {pw.Font? f, PdfColor? c}) => pw.TextStyle(font: f ?? p.sans, fontSize: t, color: c ?? noir);
  final trait = pw.BorderSide(color: noir, width: 0.6);

  pw.Widget cartouche(int i) {
    final droite = x.cartouche(i);
    return pw.Container(
        width: g.cartoucheLargeur * _mm,
        height: g.cartoucheHauteur * _mm,
        decoration: pw.BoxDecoration(border: pw.Border.all(color: noir, width: 0.6)),
        child: pw.Row(children: [
          pw.Expanded(
              flex: g.colonnes[0],
              child: pw.Container(
                  decoration: pw.BoxDecoration(border: pw.Border(right: trait)),
                  padding: const pw.EdgeInsets.all(2),
                  child: pw.Center(child: pw.Image(logo, fit: pw.BoxFit.contain)))),
          pw.Expanded(
              flex: g.colonnes[1],
              child: pw.Column(children: [
                pw.Expanded(
                    flex: g.etagesTitre[0],
                    child: pw.Container(
                        decoration: pw.BoxDecoration(border: pw.Border(bottom: trait)),
                        alignment: pw.Alignment.center,
                        child: pw.Text(x.fiche.titreHaut, style: s(11)))),
                pw.Expanded(flex: g.etagesTitre[1], child: pw.Center(child: pw.Text(x.fiche.titre, style: s(11, f: p.titre, c: bleu)))),
              ])),
          pw.Expanded(
              flex: g.colonnes[2],
              child: pw.Container(
                  decoration: pw.BoxDecoration(border: pw.Border(left: trait)),
                  child: pw.Column(children: [
                    for (var k = 0; k < droite.length; k++)
                      pw.Expanded(
                          flex: g.lignesDroite[k],
                          child: pw.Container(
                              width: double.infinity,
                              decoration: pw.BoxDecoration(border: k < droite.length - 1 ? pw.Border(bottom: trait) : null),
                              padding: const pw.EdgeInsets.only(left: 4),
                              alignment: pw.Alignment.centerLeft,
                              child: pw.Text(droite[k], style: s(8.5)))),
                  ]))),
        ]));
  }

  pw.Widget graphe(SceneOrganigramme scene) {
    final w = g.zoneLargeur * _mm, h = g.zoneHauteur * _mm;
    final a = ajusterScene(scene, w, h);
    final e = a.echelle;
    return pw.SizedBox(
        width: w,
        height: h,
        child: pw.Stack(overflow: pw.Overflow.visible, children: [
          pw.Positioned(
              left: 0,
              top: 0,
              child: pw.CustomPaint(
                  size: PdfPoint(w, h),
                  painter: (canvas, size) {
                    canvas
                      ..setStrokeColor(bleu)
                      ..setLineWidth(g.traitMm * _mm);
                    for (final t in scene.traits) {
                      canvas
                        ..moveTo(a.dx + t.x1 * e, h - (a.dy + t.y1 * e))
                        ..lineTo(a.dx + t.x2 * e, h - (a.dy + t.y2 * e))
                        ..strokePath();
                    }
                  })),
          for (final n in scene.niveaux)
            pw.Positioned(
                left: a.dx + n.x * e - 20,
                top: a.dy + n.y * e - scene.police * e * 0.7,
                child: pw.SizedBox(width: 40, child: pw.Text('${n.n}', textAlign: pw.TextAlign.center, style: s(scene.police * e * 1.1)))),
          for (final k in scene.cases)
            pw.Positioned(
                left: a.dx + k.x * e,
                top: a.dy + k.y * e,
                child: pw.Container(
                    width: k.l * e,
                    height: k.h * e,
                    decoration: pw.BoxDecoration(color: bleu, border: pw.Border.all(color: bleuFonce, width: g.bordUnites * e)),
                    padding: pw.EdgeInsets.symmetric(horizontal: g.insetX * e, vertical: g.insetY * e),
                    child: pw.Container(
                        color: bleuClair,
                        alignment: pw.Alignment.center,
                        child: k.titre.isEmpty
                            ? pw.Text(k.texte, textAlign: pw.TextAlign.center, maxLines: 3, style: s(scene.police * e))
                            : pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
                                pw.Text(k.texte, textAlign: pw.TextAlign.center, maxLines: 3, style: s(scene.police * e)),
                                pw.Text(k.titre, textAlign: pw.TextAlign.center, maxLines: 1, style: s(scene.police * e * 0.8)),
                              ])))),
        ]));
  }

  pw.Widget legende(PageLegende page) => pw.Padding(
      padding: pw.EdgeInsets.only(left: (g.legendeGauche - g.margeCote) * _mm, top: g.legendeHaut * _mm),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        for (final l in page.lignes)
          pw.SizedBox(
              height: g.legendeLigne * _mm,
              child: pw.RichText(
                  text: pw.TextSpan(style: s(g.legendeCorps), children: [
                pw.TextSpan(text: l.code, style: s(g.legendeCorps, f: p.gras)),
                pw.TextSpan(text: ' : ${l.libelle}'),
              ]))),
      ]));

  pw.Widget pied() => pw.Container(
      height: g.hauteurPied * _mm,
      alignment: pw.Alignment.bottomCenter,
      child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
        for (final l in x.pied) pw.Text(l, textAlign: pw.TextAlign.center, style: s(7.5)),
        pw.Text(x.fiche.mention, textAlign: pw.TextAlign.center, style: s(9.5, c: rouge)),
        pw.Text(x.tracabilite, textAlign: pw.TextAlign.center, style: s(5.5, c: gris)),
      ]));

  for (var i = 0; i < x.pages.length; i++) {
    final page = x.pages[i];
    doc.addPage(pw.Page(
        pageFormat: PdfPageFormat(g.largeur * _mm, g.hauteur * _mm, marginLeft: g.margeCote * _mm, marginRight: g.margeCote * _mm, marginTop: g.margeHaut * _mm, marginBottom: g.margeBas * _mm),
        build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              pw.Center(child: cartouche(i)),
              pw.SizedBox(height: g.ecartContenu * _mm),
              pw.Expanded(
                  child: switch (page) {
                PageGraphe() => graphe(page.scene),
                PageLegende() => legende(page),
              }),
              pied(),
            ])));
  }
  return doc.save();
}

/// Le code QR au PDF : la MÊME matrice que l'aperçu ([QrCodeSigh.matrice]), noir sur blanc, zone de silence de 4 modules, vectoriel.
pw.Widget _qrPdf(String texte, double cote) {
  final m = QrCodeSigh.matrice(texte);
  const marge = QrCodeSigh.zoneSilence;
  return pw.SizedBox(
      width: cote,
      height: cote,
      child: pw.CustomPaint(painter: (canvas, taille) {
        final u = taille.x / (m.length + 2 * marge);
        canvas
          ..setFillColor(PdfColors.white)
          ..drawRect(0, 0, taille.x, taille.y)
          ..fillPath()
          ..setFillColor(PdfColors.black);
        for (var r = 0; r < m.length; r++) {
          for (var c = 0; c < m.length; c++) {
            if (m[r][c]) canvas.drawRect((c + marge) * u, taille.y - (r + marge + 1) * u, u + 0.1, u + 0.1);
          }
        }
        canvas.fillPath();
      }));
}
