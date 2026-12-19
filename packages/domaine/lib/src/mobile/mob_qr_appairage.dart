/// LE TEXTE DU QR D'APPAIRAGE D'UN TÉLÉPHONE (essai piloté du 25/11/2026, défaut 5) : ce que la fenêtre du code de la console de la mère dessine en QR, et ce que le
/// téléphone sait relire. Il porte le CODE à usage unique, la CLÉ DE LA CLINIQUE et, si la mère en a un, l'adresse du RELAIS : les trois champs de l'écran d'appairage du téléphone.
///
/// Le téléphone n'a PAS de lecteur de QR (aucun accès à la caméra dans l'application) : le texte du QR se COLLE dans le champ « Texte du QR » de l'écran d'appairage
/// (un lecteur de QR du téléphone, ou une application tierce, le copie), qui remplit les trois champs. Le QR ne contient rien d'autre que ce qui s'affiche en clair à côté.
///
/// Forme : `SIGHAPP1|<code>|<clé>|<relais>` (le relais peut être vide). Le séparateur `|` n'apparaît ni dans un code (alphabet sans ambiguïté), ni dans une clé (base64) ;
/// l'adresse du relais prend tout ce qui suit le troisième séparateur.
library;

/// L'en-tête du texte : la version de la forme. Une autre version est refusée (le téléphone ne devine pas).
const String mobQrEntete = 'SIGHAPP1';

/// Le texte du QR. Les espaces d'une clé groupée par 4 pour la lecture sont retirés : le QR porte la clé EXACTE.
String mobTexteQrAppairage({required String code, required String cle, String? relais}) =>
    [mobQrEntete, code.trim().toUpperCase(), mobCleSansEspaces(cle), (relais ?? '').trim()].join('|');

/// Relit un texte de QR collé sur le téléphone. `null` : ce n'est pas un texte d'appairage SIGH (le champ reste tel quel, rien n'est inventé).
({String code, String cle, String? relais})? mobLireTexteQr(String texte) {
  final t = texte.trim();
  // La forme d'avant (écran « Clé de clinique », avant le 25/11/2026) : `sigh-mobile:1:<code>:<clé>` (une clé base64 ne contient pas « : »).
  final ancien = RegExp(r'^sigh-mobile:1:([^:]+):([^:]+)$').firstMatch(t);
  if (ancien != null) return (code: ancien.group(1)!.trim().toUpperCase(), cle: mobCleSansEspaces(ancien.group(2)!), relais: null);
  if (!t.startsWith('$mobQrEntete|')) return null;
  final p = t.split('|');
  if (p.length < 3) return null;
  final code = p[1].trim().toUpperCase();
  final cle = mobCleSansEspaces(p[2]);
  if (code.isEmpty || cle.isEmpty) return null;
  final relais = p.length > 3 ? p.sublist(3).join('|').trim() : '';
  return (code: code, cle: cle, relais: relais.isEmpty ? null : relais);
}

/// La clé sans aucun espace (une clé base64 n'en contient jamais) : ce que le téléphone saisit, même recopiée par groupes de 4.
String mobCleSansEspaces(String cle) => cle.replaceAll(RegExp(r'\s'), '');

/// La clé en GROUPES DE 4 caractères pour la lecture et la saisie à la main (« AbC1 23xy … ») ; la copie et le QR portent la clé exacte.
List<String> mobGroupesCle(String cle) {
  final c = mobCleSansEspaces(cle);
  return [for (var i = 0; i < c.length; i += 4) c.substring(i, i + 4 > c.length ? c.length : i + 4)];
}
