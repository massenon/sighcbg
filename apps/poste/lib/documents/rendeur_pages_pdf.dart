import 'dart:typed_data';

import 'package:printing/printing.dart' show Printing, PdfRaster;
import 'package:sigh_domaine/sigh_domaine.dart';

/// LE RENDU DES PAGES D'UN PDF SCANNÉ EN IMAGES (décision de l'utilisateur du 10/12/2026) : un PDF sans couche texte (pièce comptable, compte rendu de laboratoire sous-traité,
/// document patient numérisé, courrier de la GED) se lit PAGE PAR PAGE par le moteur local (Tesseract ne lit pas les PDF). Chaque page est rendue en PNG par PDFium, embarqué dans
/// l'installateur (paquet `printing`, licence Apache 2.0 ; PDFium, BSD-3-Clause / Apache 2.0) : HORS LIGNE, aucun service distant.
///
/// Le rendeur ne décide rien : il rend des images ; la file de lecture (`OcrPoste`) les passe au moteur, borne le temps, journalise. Un PDF illisible (protégé, abîmé) est REFUSÉ en
/// le nommant (`IMAGE_ILLISIBLE`), un PDF sans page aussi (`AUCUN_TEXTE`). Au-delà de [pagesMax] pages, la lecture s'arrête et le refus le dit (`FORMAT_NON_LU`) : un scan de
/// centaines de pages bloquerait la file. La résolution ([dpi]) et la borne sont des réglages techniques du rendu, pas des valeurs métier.
class RendeurPagesPdfium implements RendeurPages {
  RendeurPagesPdfium({this.dpi = 200, this.pagesMax = 50});

  /// La résolution du rendu (points par pouce) : 200 suffit à Tesseract pour un scan de bureau.
  final double dpi;

  /// Le nombre de pages au plus.
  final int pagesMax;

  /// Le rastériseur (PDFium par `printing`) ; injectable : sous `flutter test`, aucun greffon natif n'est chargé, un test pose le sien.
  static Stream<({int page, Future<Uint8List> Function() png})> Function(Uint8List octets, double dpi) rasteriser = (octets, dpi) =>
      Printing.raster(octets, dpi: dpi).map((PdfRaster r) => (page: 0, png: r.toPng));

  @override
  Future<List<EntreeOcr>> rendre(Uint8List octets, {required String langue}) async {
    final pages = <EntreeOcr>[];
    try {
      await for (final r in rasteriser(octets, dpi)) {
        if (pages.length >= pagesMax) {
          throw ErreurOcr(ocrRefus(CodeOcr.formatNonLu, 'le PDF dépasse $pagesMax pages : la lecture page par page s’arrête', 'Déposer le document en plusieurs fichiers.'));
        }
        final png = await r.png();
        pages.add(EntreeOcr(octets: png, format: 'png', langue: langue, mime: 'image/png', page: pages.length + 1));
      }
    } on ErreurOcr {
      rethrow;
    } catch (e) {
      throw ErreurOcr(ocrRefus(CodeOcr.imageIllisible, 'le PDF n’a pas pu être rendu en images (${e.runtimeType})'));
    }
    if (pages.isEmpty) throw ErreurOcr(ocrRefus(CodeOcr.aucunTexte, 'le PDF ne porte aucune page à lire'));
    return pages;
  }
}
