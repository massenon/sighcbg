import 'package:flutter/material.dart';
import 'package:qr/qr.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show mobGroupesCle;

import '../core/jetons_shell.dart';

/// LE CODE QR D'UN TEXTE (essai piloté du 25/11/2026, défaut 5) : encodeur local (paquet `qr`, MIT, Dart pur, aucune requête réseau), correction d'erreur M,
/// mode octet pour un texte qui n'est pas que chiffres ou majuscules. Dessiné module par module en `CustomPainter`, NOIR SUR BLANC (contraste maximal, aucune
/// teinte du thème : un lecteur de QR ne lit pas une couleur douce), avec sa ZONE DE SILENCE de 4 modules (norme ISO/IEC 18004).
class QrCodeSigh extends StatelessWidget {
  const QrCodeSigh(this.texte, {super.key, this.taille = 180, this.libelle = 'Code QR'});
  final String texte;
  final double taille;
  final String libelle;

  /// La zone de silence, en modules (4 : la valeur de la norme).
  static const int zoneSilence = 4;

  /// La matrice du QR de [texte] : `true` = module sombre. Correction M ; la version (1 à 40) est la plus petite qui contient le texte.
  static List<List<bool>> matrice(String texte) {
    final image = QrImage(QrCode.fromData(data: texte, errorCorrectLevel: QrErrorCorrectLevel.M));
    return [
      for (var r = 0; r < image.moduleCount; r++) [for (var c = 0; c < image.moduleCount; c++) image.isDark(r, c)]
    ];
  }

  @override
  Widget build(BuildContext context) => Semantics(
      image: true,
      label: libelle,
      child: SizedBox(width: taille, height: taille, child: CustomPaint(painter: PeintreQr(matrice(texte)))));
}

/// Le peintre d'une matrice QR (aperçu, écran) : fond blanc, modules noirs, zone de silence comprise dans la taille.
class PeintreQr extends CustomPainter {
  PeintreQr(this.modules);
  final List<List<bool>> modules;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final n = modules.length;
    final u = size.width / (n + 2 * QrCodeSigh.zoneSilence);
    final p = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (modules[r][c]) canvas.drawRect(Rect.fromLTWH((c + QrCodeSigh.zoneSilence) * u, (r + QrCodeSigh.zoneSilence) * u, u + 0.4, u + 0.4), p);
      }
    }
  }

  @override
  bool shouldRepaint(PeintreQr o) => !identical(o.modules, modules);
}

/// UNE CLÉ LISIBLE SANS AMBIGUÏTÉ (essai piloté du 25/11/2026 : la clé affichée mélangeait I, l et 1) : police à chasse fixe du kit (`LiberationMono`), GROUPES DE 4
/// caractères, chiffres d'une autre couleur que les lettres, ZÉRO BARRÉ (tracé, indépendant de la police). Ce qu'on copie reste la clé exacte, sans espace.
class CleLisible extends StatelessWidget {
  const CleLisible(this.cle, {super.key, this.taille = 15});
  final String cle;
  final double taille;

  @override
  Widget build(BuildContext context) {
    final groupes = mobGroupesCle(cle);
    return Semantics(
      label: 'Clé : ${groupes.join(' ')}',
      excludeSemantics: true,
      child: Wrap(spacing: taille * 0.8, runSpacing: 6, children: [
        for (final g in groupes)
          Text.rich(TextSpan(children: [for (final ch in g.split('')) _caractere(ch)]), key: ValueKey('cle-groupe-$g')),
      ]),
    );
  }

  InlineSpan _caractere(String ch) {
    final chiffre = RegExp(r'[0-9]').hasMatch(ch);
    final style = TextStyle(
        fontFamily: 'LiberationMono', fontSize: taille, height: 1.3, fontWeight: FontWeight.w600, color: chiffre ? JetonsShell.navy700 : JetonsShell.slate900);
    if (ch != '0') return TextSpan(text: ch, style: style);
    // Le zéro BARRÉ : tracé par-dessus le glyphe (la police n'a pas de variante barrée garantie).
    return WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: CustomPaint(foregroundPainter: _Barre(style.color!), child: Text('0', style: style)));
  }
}

class _Barre extends CustomPainter {
  _Barre(this.couleur);
  final Color couleur;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = couleur
      ..strokeWidth = size.width * 0.12
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(size.width * 0.78, size.height * 0.22), Offset(size.width * 0.22, size.height * 0.8), p);
  }

  @override
  bool shouldRepaint(_Barre o) => o.couleur != couleur;
}
