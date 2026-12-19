// DÉRIVÉ DE LA MAQUETTE BAGUIDI (tailwind.config.js), ÉDITÉ À LA MAIN le 06/11/2026 : la chaîne d'engendrement d'origine
// (build/gen-poste-assets.js depuis docs/design/design-tokens.json) reste chez l'éditeur (dépôt SIGH-CBG) et n'est pas dans ce dépôt.
// Constantes de couleur de la coque. Les « slate » sont la palette neutre par défaut de Tailwind, utilisée par la maquette.
// Charte BAGUIDI : `navy` est RÉAFFECTÉ comme dans la maquette (50 à 900 = Bleu Santé, 950 = Noir Anthracite) ;
// les palettes coeur/sante/anthracite sont NOUVELLES ; success/warning/danger/info et les OMBRES (teinte rgb(11 30 61),
// l'ancien navy-950, volontairement non remappée) ne changent pas.
import 'package:flutter/painting.dart';

class JetonsShell {
  JetonsShell._();
  static const Color navy50 = Color(0xFFEEF4FC);
  static const Color navy100 = Color(0xFFD9E7F8);
  static const Color navy200 = Color(0xFFB6D0F1);
  static const Color navy300 = Color(0xFF8AB3E8);
  static const Color navy400 = Color(0xFF5590DA);
  static const Color navy500 = Color(0xFF2F74CC);
  static const Color navy600 = Color(0xFF1565C0);
  static const Color navy700 = Color(0xFF1253A0);
  static const Color navy800 = Color(0xFF124684);
  static const Color navy900 = Color(0xFF123A6B);
  static const Color navy950 = Color(0xFF212121);

  /// Rouge Cœur : couleur principale / actions (base 500). N'est PAS le rouge d'erreur (`danger`).
  static const Color coeur50 = Color(0xFFFDECEC);
  static const Color coeur100 = Color(0xFFFBD8D8);
  static const Color coeur200 = Color(0xFFF6B1B1);
  static const Color coeur300 = Color(0xFFEE8383);
  static const Color coeur400 = Color(0xFFE35555);
  static const Color coeur500 = Color(0xFFD32F2F);
  static const Color coeur600 = Color(0xFFB62222);
  static const Color coeur700 = Color(0xFF971C1C);
  static const Color coeur800 = Color(0xFF7D1A1A);
  static const Color coeur900 = Color(0xFF671717);
  static const Color coeur950 = Color(0xFF3F0D0D);

  /// Bleu Santé : secondaire / titres, badges (base 600).
  static const Color sante50 = Color(0xFFEEF4FC);
  static const Color sante100 = Color(0xFFD9E7F8);
  static const Color sante200 = Color(0xFFB6D0F1);
  static const Color sante300 = Color(0xFF8AB3E8);
  static const Color sante400 = Color(0xFF5590DA);
  static const Color sante500 = Color(0xFF2F74CC);
  static const Color sante600 = Color(0xFF1565C0);
  static const Color sante700 = Color(0xFF1253A0);
  static const Color sante800 = Color(0xFF124684);
  static const Color sante900 = Color(0xFF123A6B);
  static const Color sante950 = Color(0xFF0C2647);

  /// Noir Anthracite : textes et barres sombres.
  static const Color anthracite800 = Color(0xFF2B2B2B);
  static const Color anthracite900 = Color(0xFF212121);
  static const Color anthracite950 = Color(0xFF1A1A1A);

  /// Le VOILE derrière une modale ou un tiroir : l'ancien navy-950 à 40 % (`bg-navy-950/40` de la maquette), volontairement non remappé. Le seul voile du poste.
  static const Color scrim = Color(0x660B1E3D);
  static const Color success50 = Color(0xFFEEFBF4);
  static const Color success100 = Color(0xFFD6F5E3);
  static const Color success200 = Color(0xFFB0E9CC);
  static const Color success300 = Color(0xFF7BD7AE);
  static const Color success400 = Color(0xFF45BD8B);
  static const Color success500 = Color(0xFF22A170);
  static const Color success600 = Color(0xFF15825A);
  static const Color success700 = Color(0xFF12684A);
  static const Color success800 = Color(0xFF12523C);
  static const Color success900 = Color(0xFF104433);
  static const Color warning50 = Color(0xFFFFF8EB);
  static const Color warning100 = Color(0xFFFFEDC6);
  static const Color warning200 = Color(0xFFFFD888);
  static const Color warning300 = Color(0xFFFFBE4A);
  static const Color warning400 = Color(0xFFFFA620);
  static const Color warning500 = Color(0xFFF98307);
  static const Color warning600 = Color(0xFFDD5F02);
  static const Color warning700 = Color(0xFFB74106);
  static const Color warning800 = Color(0xFF94320C);
  static const Color warning900 = Color(0xFF7A2A0D);
  static const Color danger50 = Color(0xFFFEF2F2);
  static const Color danger100 = Color(0xFFFEE2E2);
  static const Color danger200 = Color(0xFFFECACA);
  static const Color danger300 = Color(0xFFFCA5A5);
  static const Color danger400 = Color(0xFFF87171);
  static const Color danger500 = Color(0xFFEF4444);
  static const Color danger600 = Color(0xFFDC2626);
  static const Color danger700 = Color(0xFFB91C1C);
  static const Color danger800 = Color(0xFF991B1B);
  static const Color danger900 = Color(0xFF7F1D1D);
  static const Color info50 = Color(0xFFEFF8FF);
  static const Color info100 = Color(0xFFDBEEFE);
  static const Color info200 = Color(0xFFBFE2FE);
  static const Color info300 = Color(0xFF92D0FD);
  static const Color info400 = Color(0xFF61B6FA);
  static const Color info500 = Color(0xFF3B98F6);
  static const Color info600 = Color(0xFF257AEB);
  static const Color info700 = Color(0xFF1D63D8);
  static const Color info800 = Color(0xFF1E51AF);
  static const Color info900 = Color(0xFF1E468A);
  static const Color slate50 = Color(0xFFF8FAFC);
  static const Color slate100 = Color(0xFFF1F5F9);
  static const Color slate200 = Color(0xFFE2E8F0);
  static const Color slate300 = Color(0xFFCBD5E1);
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate600 = Color(0xFF475569);
  static const Color slate700 = Color(0xFF334155);
  static const Color slate800 = Color(0xFF1E293B);
  static const Color slate900 = Color(0xFF0F172A);
  /// Ombres de tailwind.config.js (boxShadow card / raise / pop), couleur rgb(11 30 61), conservée telle quelle par la maquette Baguidi.
  static const Color _ombre = Color(0xFF0B1E3D);
  static const List<BoxShadow> ombreCarte = [
    BoxShadow(color: Color.fromRGBO(11, 30, 61, 0.05), offset: Offset(0, 1), blurRadius: 2),
    BoxShadow(color: Color.fromRGBO(11, 30, 61, 0.06), offset: Offset(0, 1), blurRadius: 3),
  ];
  static const List<BoxShadow> ombreRelief = [
    BoxShadow(color: Color.fromRGBO(11, 30, 61, 0.10), offset: Offset(0, 4), blurRadius: 12, spreadRadius: -2),
    BoxShadow(color: Color.fromRGBO(11, 30, 61, 0.06), offset: Offset(0, 2), blurRadius: 6, spreadRadius: -2),
  ];
  static const List<BoxShadow> ombrePop = [
    BoxShadow(color: Color.fromRGBO(11, 30, 61, 0.22), offset: Offset(0, 12), blurRadius: 32, spreadRadius: -8),
  ];
  static Color get ombre => _ombre;

  /// TAILLE DU TEXTE DE LA BARRE DES RUBANS ET DE SES MÉGA-MENUS (Direction, 09/12/2026) : la référence est la taille des TITRES DES RUBANS (14, et 12,5 en
  /// « libellés compacts », sous `Ruban.largeurLibellesCompacts`) ; les textes du méga-menu (titres de rangée, pastilles d'écran) l'adoptent. Une seule source.
  static const double texteRuban = 14;
  static const double texteRubanCompact = 12.5;
  static double tailleTexteRuban({required bool compact}) => compact ? texteRubanCompact : texteRuban;
}
