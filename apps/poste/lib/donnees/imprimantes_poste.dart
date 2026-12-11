import 'dart:convert';
import 'dart:io';

/// LES IMPRIMANTES CONNECTÉES À CE POSTE (Direction, 04/12/2026 : « le logiciel détecte les imprimantes connectées », papier de 80 mm, on peut changer d'imprimante).
///
/// Le système d'exploitation sait quelles imprimantes sont installées : sous Windows, la liste du gestionnaire d'impression (`Win32_Printer`), sous Linux et macOS celle de CUPS
/// (`lpstat`). Rien n'est écrit : on LIT seulement. Aucun modèle n'est imposé : la clinique choisit dans la liste ; une imprimante thermique de tickets (Epson TM, Star, Bixolon,
/// série « POS » ou « Receipt »…) est seulement annoncée comme probable. Les imprimantes virtuelles (PDF, XPS, OneNote, télécopie) sont signalées et rangées en dernier.
class ImprimanteSysteme {
  const ImprimanteSysteme({required this.nom, this.port = '', this.pilote = '', this.horsLigne = false, this.parDefaut = false});

  /// Le nom installé dans le système : c'est lui qui servira à désigner l'imprimante.
  final String nom;

  /// Le port du système (USB001, IP_192.168.1.20, COM3…) ou l'adresse du périphérique ; vide si inconnu.
  final String port;
  final String pilote;
  final bool horsLigne;
  final bool parDefaut;

  static final RegExp _virtuelle = RegExp(r'(print to pdf|\bpdf\b|xps|onenote|fax|télécopie|telecopie|document writer|cups-pdf|anydesk|remote|bureau à distance)', caseSensitive: false);
  static final RegExp _ticket = RegExp(r'(\bTM-?[A-Za-z]?\d|epson|star\s?(tsp|mc)|bixolon|x-?printer|gprinter|sunmi|rongta|munbyn|\bpos\b|receipt|ticket|thermal|thermique)', caseSensitive: false);

  /// Une imprimante qui n'imprime pas sur du papier (PDF, XPS, OneNote, télécopie) ou dont le port est un fichier.
  bool get virtuelle => _virtuelle.hasMatch('$nom $pilote') || {'PORTPROMPT:', 'FILE:', 'NUL:'}.contains(port.toUpperCase());

  /// Le nom ou le pilote évoque une imprimante de tickets : un indice, pas une certitude.
  bool get ticketProbable => !virtuelle && _ticket.hasMatch('$nom $pilote');

  /// Comment le port se lit pour la clinique : « USB », « réseau », « série »… ; le texte du système sinon.
  String get interface {
    final p = port.toUpperCase();
    if (p.isEmpty) return '';
    if (p.startsWith('USB') || p.startsWith('USB://')) return 'USB ($port)';
    if (p.startsWith('IP_') || p.startsWith('WSD') || RegExp(r'^\d{1,3}(\.\d{1,3}){3}').hasMatch(p) || p.startsWith('SOCKET:') || p.startsWith('IPP') || p.startsWith('LPD')) return 'réseau ($port)';
    if (RegExp(r'^COM\d+').hasMatch(p) || p.startsWith('SERIAL:')) return 'série ($port)';
    if (RegExp(r'^LPT\d+').hasMatch(p) || p.startsWith('PARALLEL:')) return 'parallèle ($port)';
    return port;
  }

  /// Le libellé de la liste : nom, interface, et ce qui compte pour choisir.
  String get libelle {
    final notes = [
      if (ticketProbable) 'ticket probable',
      if (virtuelle) 'virtuelle',
      if (horsLigne) 'hors ligne',
      if (parDefaut) 'par défaut',
    ];
    return [nom, if (interface.isNotEmpty) interface, if (notes.isNotEmpty) notes.join(', ')].join(' — ');
  }
}

/// Un faux système injecté par les essais (jamais réglé en production).
Future<List<ImprimanteSysteme>> Function()? detectionPourTests;

/// Lance une commande du système (injectable pour les essais).
typedef LanceurCommande = Future<ProcessResult> Function(String exe, List<String> args);

/// Les imprimantes de ce poste, les imprimantes de tickets probables d'abord, les virtuelles en dernier. Une liste vide dit « aucune détectée » (ou « impossible à lire ») : jamais une erreur
/// qui bloquerait l'écran. Sous `flutter test`, rien n'est lancé (liste vide) sauf [detectionPourTests].
Future<List<ImprimanteSysteme>> detecterImprimantes({LanceurCommande? lanceur}) async {
  if (detectionPourTests != null) return _ranger(await detectionPourTests!());
  if (lanceur == null && Platform.environment.containsKey('FLUTTER_TEST')) return const [];
  final lancer = lanceur ?? (String exe, List<String> args) => Process.run(exe, args, stdoutEncoding: utf8, stderrEncoding: utf8);
  try {
    if (Platform.isWindows) {
      final r = await lancer('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r'[Console]::OutputEncoding=[Text.Encoding]::UTF8; Get-CimInstance Win32_Printer | Select-Object Name,PortName,DriverName,Default,WorkOffline | ConvertTo-Json -Compress',
      ]).timeout(const Duration(seconds: 15));
      return r.exitCode == 0 ? _ranger(imprimantesDepuisPowerShell('${r.stdout}')) : const [];
    }
    final r = await lancer('lpstat', ['-v', '-d']).timeout(const Duration(seconds: 10));
    return r.exitCode == 0 ? _ranger(imprimantesDepuisLpstat('${r.stdout}')) : const [];
  } catch (_) {
    return const [];
  }
}

List<ImprimanteSysteme> _ranger(List<ImprimanteSysteme> l) {
  int rang(ImprimanteSysteme i) => i.ticketProbable ? 0 : (i.virtuelle ? 2 : 1);
  return [...l]..sort((a, b) {
      final c = rang(a).compareTo(rang(b));
      return c != 0 ? c : a.nom.toLowerCase().compareTo(b.nom.toLowerCase());
    });
}

/// La sortie JSON de `Get-CimInstance Win32_Printer | ConvertTo-Json` : un objet seul, ou une liste.
List<ImprimanteSysteme> imprimantesDepuisPowerShell(String json) {
  final t = json.trim();
  if (t.isEmpty) return const [];
  Object? brut;
  try {
    brut = jsonDecode(t);
  } on FormatException {
    return const [];
  }
  final liste = brut is List ? brut : [brut];
  return [
    for (final e in liste)
      if (e is Map && '${e['Name'] ?? ''}'.trim().isNotEmpty)
        ImprimanteSysteme(
            nom: '${e['Name']}'.trim(),
            port: '${e['PortName'] ?? ''}'.trim(),
            pilote: '${e['DriverName'] ?? ''}'.trim(),
            horsLigne: e['WorkOffline'] == true,
            parDefaut: e['Default'] == true),
  ];
}

/// La sortie de `lpstat -v -d` : « device for NOM: uri » et « system default destination: NOM ».
List<ImprimanteSysteme> imprimantesDepuisLpstat(String sortie) {
  String? defaut;
  final trouvees = <String, String>{};
  for (final l in const LineSplitter().convert(sortie)) {
    final d = RegExp(r'^device for (.+?):\s*(.*)$').firstMatch(l);
    if (d != null) trouvees[d.group(1)!.trim()] = d.group(2)!.trim();
    final s = RegExp(r'destination par d[ée]faut du syst[èe]me\s*:\s*(.+)$|system default destination:\s*(.+)$', caseSensitive: false).firstMatch(l);
    if (s != null) defaut = (s.group(1) ?? s.group(2))!.trim();
  }
  return [for (final e in trouvees.entries) ImprimanteSysteme(nom: e.key, port: e.value, parDefaut: e.key == defaut)];
}
