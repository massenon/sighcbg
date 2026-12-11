/// LES SMS PAR LE RELAIS (ADR-0009, décision de la Direction de Baguidi du 16/11/2026, `docs/prd/DECISIONS-16-11-ASSISTANT-AI-AK.md` § 8).
///
/// La mère COMPOSE le SMS à partir d'un modèle de message ; le relais ne reçoit qu'un numéro au format international et un texte déjà composé, qu'il efface
/// après l'envoi. Ce fichier porte les règles PURES de la composition, appliquées au poste (avant de déposer) ET au service de la mère (avant d'envoyer au
/// relais) — une règle, deux contrôles, jamais deux exemplaires :
///
///  * AUCUN CONTENU MÉDICAL : un rappel dit le jour, l'heure et la clinique. Un texte qui contient un mot de [smsMotsInterdits] est REFUSÉ
///    (`SMS_CONTENU_MEDICAL`) en nommant le mot. La liste est une PROPOSITION, marquée [smsStatutMotsInterdits] : à valider par un médecin ;
///  * AUCUN NOM : la variable `{{nom}}` n'est JAMAIS remplacée dans un SMS (le relais ne doit pas voir un nom à côté d'un numéro) ; elle est retirée et la
///    ponctuation qui l'entourait resserrée. Le texte qui partira est montré tel quel avant l'envoi ;
///  * une variable inconnue ou sans valeur est un refus nommé (un patient ne doit jamais recevoir « {{rdv}} ») ;
///  * le numéro est ramené au format international (`+` et 8 à 15 chiffres) ; un numéro local reçoit l'indicatif du pays ([smsIndicatifDefaut], le Bénin) ;
///  * UNE SEULE EXCEPTION aux mots interdits (Direction, 03/12/2026) : le SLOGAN OFFICIEL de la clinique, tel que l'identité l'enregistre (`IdentiteClinique.slogan`), est toléré
///    dans un SMS d'anniversaire ou de vœux même s'il porte un mot interdit (« santé »). Voir [smsMotsInterditsTrouves].
library;

import '../impression/identite.dart';

/// LES RÉGLAGES DATÉS DES ENVOIS AUTOMATIQUES (E5200, registre `parametres`, famille `sms`) : jamais une valeur écrite dans le code. Leurs définitions (défauts, bornes) sont dans
/// `definitions.dart` ; le service de la mère les lit à la date du jour (`smsAutoReglageA`).
const String cleSmsRappelRdvActif = 'sms.rappelRdvActif';
const String cleSmsVoeuxAnniversaireActif = 'sms.voeuxAnniversaireActif';
const String cleSmsHeureExecution = 'sms.heureExecution';
const String cleSmsDelaiRappelHeures = 'sms.delaiRappelHeures';

/// Longueur maximale d'un SMS composé (caractères) : la même borne que le schéma du relais (`App\Relais\Sms\FileSms`, `relais-sms.js`).
const int smsLongueurMax = 320;

/// Cinq tentatives d'envoi au plus, côté relais (ADR-0009) : affiché au poste, jamais réglé depuis le poste.
const int smsTentativesMax = 5;

/// L'indicatif téléphonique ajouté à un numéro saisi sans indicatif : le Bénin (+229).
const String smsIndicatifDefaut = '229';

/// L'interrupteur de la passerelle est FERMÉ par défaut : un flux de numéros personnels hors du poste est un acte que la clinique ouvre en connaissance de cause.
const bool smsActifDefaut = false;

/// Le statut de la liste des mots interdits, affiché tel quel à l'écran « Passerelle SMS ».
const String smsStatutMotsInterdits = 'Liste proposée, à valider par un médecin';

/// LES MOTS INTERDITS DANS UN SMS (proposition, À VALIDER PAR UN MÉDECIN). Écrits sans accent ni majuscule : le contrôle compare un texte ramené à la même
/// forme. Chaque entrée se reconnaît en DÉBUT de mot, suivie de trois lettres au plus (pluriels et féminins : « analyses », « séropositive »).
const List<String> smsMotsInterdits = [
  // diagnostic et maladies
  'diagnostic', 'maladie', 'pathologie', 'symptome', 'vih', 'sida', 'seropositi', 'paludisme', 'hepatite', 'tuberculose', 'cancer', 'tumeur', 'diabete',
  'hypertension', 'infection', 'ist', 'mst', 'syphilis', 'covid', 'depression', 'psychiatri', 'toxicomanie', 'alcoolisme',
  // le mot « santé » lui-même : un SMS reçu sur un téléphone partagé ne doit pas annoncer qu'il vient d'une démarche de soin (E5200)
  'sante',
  // santé de la femme
  'grossesse', 'enceinte', 'accouchement', 'avortement', 'ivg', 'fausse couche', 'contraception', 'planning familial', 'sterilet',
  // examens et résultats
  'depistage', 'analyse', 'resultat', 'examen', 'bilan sanguin', 'prelevement', 'echographie', 'radiographie', 'scanner', 'irm', 'biopsie',
  // soins
  'ordonnance', 'medicament', 'traitement', 'hospitalisation', 'chirurgie', 'chirurgical', 'motif de consultation', 'deces',
];

/// LES OCCASIONS QUE LE CANAL SMS ADMET (E5200, étendu le 02/12/2026 sur décision de la Direction et VALIDÉ par elle le 03/12/2026, ADR-0009 : les six occasions sont proposées au SMS). « Résultat disponible » (`resultat`) et « Rappel
/// de règlement » (`echeance`) ne sont proposables que parce que leur TEXTE est neutre (« un document vous attend », « passer à l'accueil » : ni examen, ni acte, ni dette, ni montant) ; la liste
/// des mots interdits ([smsMotsInterdits]) et le contrôle à la composition ne sont PAS assouplis : un texte réécrit avec « résultat » reste refusé.
const List<String> smsOccasionsAdmises = ['anniversaire', 'nouvel_an', 'fete', 'rdv', 'resultat', 'echeance'];

/// Un modèle de message est PROPOSABLE au canal SMS quand son occasion est admise ET que son texte ne porte aucun mot de [smsMotsInterdits] (hors slogan officiel, [slogan]). Le même contrôle
/// se refait à la composition (`smsControler`) : proposer ce qui serait refusé ferait croire qu'il manque quelque chose.
bool smsModeleProposable({required Object? occasion, required String texte, String? slogan}) =>
    smsOccasionsAdmises.contains('$occasion') && smsMotsInterditsTrouves(texte, slogan: slogan).isEmpty;

/// Le motif pour lequel un modèle n'est PAS proposé au SMS (`null` : proposable) : affiché à l'écran des modèles, jamais silencieux.
String? smsMotifModeleNonProposable({required Object? occasion, required String texte, String? slogan}) {
  if (!smsOccasionsAdmises.contains('$occasion')) return 'Cette occasion n’est pas proposée par SMS.';
  final mots = smsMotsInterditsTrouves(texte, slogan: slogan);
  return mots.isEmpty ? null : 'Le texte contient « ${mots.first} » : mot interdit dans un SMS.';
}

/// Les modèles NEUTRES proposés au canal SMS (occasion, intitulé, texte), à valider par la Direction : le jour, l'heure et la clinique, jamais une donnée de santé. Ils s'ajoutent
/// aux modèles de la maquette (`cfaModelesProposes`), dont deux vœux disent « santé » et que le SMS refuse donc.
const List<(String, String, String)> smsModelesProposes = [
  ('anniversaire', 'Anniversaire (SMS)', 'Bonjour {{nom}}, toute l’équipe de {{clinique}} vous souhaite un très joyeux anniversaire.'),
  ('nouvel_an', 'Vœux de nouvel an (SMS)', 'Bonjour {{nom}}, {{clinique}} vous présente ses meilleurs vœux pour la nouvelle année : paix et prospérité à vous et à toute votre famille.'),
  ('fete', 'Vœux de fête (SMS)', 'Bonjour {{nom}}, {{clinique}} vous souhaite une excellente fête, entouré des vôtres.'),
  ('rdv', 'Rappel de rendez-vous (SMS)', 'Bonjour {{nom}}, nous vous rappelons votre rendez-vous à {{clinique}} le {{rdv}}. Pour toute modification, appelez le {{telephone}}.'),
];

/// Les variables qu'un SMS peut porter. `{{nom}}` n'y figure pas : il est retiré, jamais remplacé.
const List<String> smsVariablesPermises = ['{{clinique}}', '{{telephone}}', '{{date}}', '{{rdv}}'];

/// Le modèle du message d'essai (« Tester l'envoi ») : la même composition, les mêmes contrôles.
const String smsModeleEssai = 'Message d’essai de la passerelle SMS de {{clinique}}. Merci de ne pas répondre.';

/// UN FOURNISSEUR DE SMS que le relais sait piloter (ADR-0009, décision du 17/11/2026 : Vonage ET Twilio, à côté du pilote HTTP générique et du pilote
/// d'essai). Le CHOIX est un réglage du relais (`RELAIS_SMS_PILOTE` de son `.env`) : le poste ne le règle pas, il le LIT (`GET /mere/sms/etat`) et dit
/// quelles variables le relais attend pour ce fournisseur. Les identifiants eux-mêmes ne quittent jamais le `.env` du relais. [parametres] = les NOMS
/// des variables (jamais des valeurs) ; la liste reflète `apps/web/config/relais.php`.
class SmsFournisseur {
  const SmsFournisseur({required this.cle, required this.libelle, required this.envoie, required this.parametres, required this.aide});

  /// La valeur de `RELAIS_SMS_PILOTE`.
  final String cle;
  final String libelle;

  /// Faux pour le pilote d'essai : aucun SMS ne part réellement.
  final bool envoie;
  final List<String> parametres;
  final String aide;
}

/// Les fournisseurs reconnus par le relais, dans l'ordre où l'écran les présente.
const List<SmsFournisseur> smsFournisseurs = [
  SmsFournisseur(
      cle: 'vonage',
      libelle: 'Vonage',
      envoie: true,
      parametres: ['RELAIS_SMS_VONAGE_CLE', 'RELAIS_SMS_VONAGE_SECRET', 'RELAIS_SMS_EXPEDITEUR'],
      aide: 'API SMS de Vonage : clé et secret d’API, expéditeur (numéro ou nom alphanumérique admis par le pays de destination).'),
  SmsFournisseur(
      cle: 'twilio',
      libelle: 'Twilio',
      envoie: true,
      parametres: ['RELAIS_SMS_TWILIO_SID', 'RELAIS_SMS_TWILIO_TOKEN', 'RELAIS_SMS_EXPEDITEUR (ou RELAIS_SMS_TWILIO_SERVICE)'],
      aide: 'API Messages de Twilio : identifiant de compte (SID) et jeton, puis un numéro expéditeur ou un service de messagerie.'),
  SmsFournisseur(
      cle: 'http',
      libelle: 'HTTP générique',
      envoie: true,
      parametres: ['RELAIS_SMS_HTTP_URL', 'RELAIS_SMS_HTTP_CLE', 'RELAIS_SMS_EXPEDITEUR'],
      aide: 'Pour un fournisseur dont l’API tient dans un simple POST JSON : adresse, clé, en-tête et noms des champs se règlent dans le fichier du relais (RELAIS_SMS_HTTP_*).'),
  SmsFournisseur(
      cle: 'journal',
      libelle: 'Journal (essai, n’envoie rien)',
      envoie: false,
      parametres: [],
      aide: 'Pilote d’essai : la file, le plafond et l’effacement s’éprouvent sans fournisseur ; aucun SMS ne part réellement.'),
];

/// Le fournisseur de clé [cle] (la valeur lue au relais), `null` s'il n'est pas reconnu.
SmsFournisseur? smsFournisseurDe(String? cle) {
  for (final f in smsFournisseurs) {
    if (f.cle == cle) return f;
  }
  return null;
}

/// Un refus nommé : un code stable, un motif lisible, le geste qui corrige.
class SmsRefus {
  const SmsRefus(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  @override
  String toString() => '$code — $motif';
}

/// Le résultat d'une composition : le numéro et le texte qui partiraient, ou le refus.
class SmsCompose {
  const SmsCompose({this.numero, this.texte, this.refus, this.nomRetire = false});
  final String? numero;
  final String? texte;
  final SmsRefus? refus;

  /// Vrai quand le modèle portait `{{nom}}` : l'écran dit que le nom n'est pas envoyé.
  final bool nomRetire;
  bool get ok => refus == null;
}

const Map<String, String> _sansAccent = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i', 'í': 'i', 'ô': 'o', 'ö': 'o', 'ó': 'o',
  'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae', '’': "'",
};

/// Ramène un texte à la forme de comparaison : minuscules, sans accent.
String smsFormeComparaison(String texte) {
  final b = StringBuffer();
  for (final r in texte.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    b.write(_sansAccent[c] ?? c);
  }
  return b.toString();
}

/// Les mots interdits présents dans [texte] (dans l'ordre de la liste), vide s'il n'y en a aucun.
///
/// EXCEPTION ÉTROITE (Direction, 03/12/2026) : le SLOGAN OFFICIEL de la clinique est toléré. [slogan] vaut, sauf indication contraire, `IdentiteClinique.slogan` (l'identité enregistrée à
/// l'écran « Identité & papier à en-tête » : jamais une phrase écrite ici). Seule la phrase ENTIÈRE, mot pour mot (casse, accents et ponctuation finale ignorés), bornée par des
/// non-lettres, est écartée avant le contrôle ; « santé » ailleurs dans le texte, ou un fragment du slogan, reste refusé. Un slogan vide ne tolère rien.
List<String> smsMotsInterditsTrouves(String texte, {List<String> liste = smsMotsInterdits, String? slogan}) {
  var t = smsFormeComparaison(texte);
  final s = smsFormeComparaison(slogan ?? IdentiteClinique.slogan).replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'[\s.!…]+$'), '').trim();
  if (s.isNotEmpty) {
    t = t.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp('(^|[^a-z0-9])${RegExp.escape(s)}(\$|[^a-z0-9])'), ' ');
  }
  return [
    for (final mot in liste)
      if (RegExp('(^|[^a-z0-9])${RegExp.escape(smsFormeComparaison(mot))}[a-z]{0,3}(\$|[^a-z0-9])').hasMatch(t)) mot,
  ];
}

/// Le numéro au format international (`+229…`), ou `null` s'il n'en est pas un. Espaces, points, tirets et parenthèses sont ignorés ; « 00 » vaut « + » ;
/// un numéro sans indicatif reçoit [indicatif].
String? smsNormaliserNumero(String brut, {String indicatif = smsIndicatifDefaut}) {
  var s = brut.trim().replaceAll(RegExp(r'[\s.\-()/]'), '');
  if (s.isEmpty) return null;
  if (s.startsWith('00')) s = '+${s.substring(2)}';
  if (!s.startsWith('+')) s = '+$indicatif$s';
  return RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(s) ? s : null;
}

/// Le numéro masqué du journal de la mère : l'indicatif et les deux derniers chiffres (« +229 •••••••• 01 »).
String smsMasquerNumero(String numero) {
  if (numero.length < 6) return '••••';
  final indic = numero.startsWith('+229') ? '+229' : numero.substring(0, 3);
  return '$indic ${'•' * (numero.length - indic.length - 2)} ${numero.substring(numero.length - 2)}';
}

/// CONTRÔLE d'un SMS déjà composé (le service de la mère le refait avant d'envoyer au relais) : numéro international, texte non vide et borné, aucune
/// variable restée, aucun mot interdit. `null` : conforme.
SmsRefus? smsControler({required String numero, required String texte, String? slogan}) {
  if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(numero)) {
    return const SmsRefus('SMS_NUMERO_INVALIDE', 'Le numéro n’est pas au format international (« + » puis 8 à 15 chiffres).', 'Corriger le numéro de téléphone.');
  }
  if (texte.trim().isEmpty) return const SmsRefus('SMS_TEXTE_VIDE', 'Le texte du SMS est vide.', 'Choisir un modèle de message qui porte un texte.');
  if (texte.runes.length > smsLongueurMax) {
    return SmsRefus('SMS_TROP_LONG', 'Le texte fait ${texte.runes.length} caractères : $smsLongueurMax au plus.', 'Raccourcir le modèle de message.');
  }
  if (RegExp(r'[\x00-\x09\x0B-\x1F\x7F]').hasMatch(texte)) {
    return const SmsRefus('SMS_CARACTERE_INTERDIT', 'Le texte porte un caractère de contrôle.', 'Retirer le caractère du modèle de message.');
  }
  final reste = RegExp(r'\{\{[^}]*\}\}').firstMatch(texte);
  if (reste != null) {
    return SmsRefus('SMS_VARIABLE_INCONNUE', 'Le texte porte encore la variable ${reste.group(0)} : un patient ne doit jamais la recevoir.',
        'Retirer la variable du modèle ou la remplacer par une variable permise (${smsVariablesPermises.join(', ')}).');
  }
  final interdits = smsMotsInterditsTrouves(texte, slogan: slogan);
  if (interdits.isNotEmpty) {
    return SmsRefus('SMS_CONTENU_MEDICAL', 'Le texte contient un mot interdit dans un SMS (« ${interdits.first} ») : un SMS ne porte aucun contenu médical.',
        'Un rappel dit le jour, l’heure et la clinique : retirer le mot du modèle de message.');
  }
  return null;
}

/// COMPOSE un SMS depuis le texte d'un modèle. `{{nom}}` est retiré (jamais remplacé) ; `{{clinique}}`, `{{telephone}}`, `{{date}}` et `{{rdv}}` sont remplacés ;
/// une variable sans valeur ou inconnue, un numéro invalide, un texte trop long ou porteur d'un mot interdit : refus nommé.
SmsCompose smsComposer({
  required String modele,
  required String numero,
  required String clinique,
  String telephone = '',
  String? date,
  String? rdv,
  String? slogan,
}) {
  final n = smsNormaliserNumero(numero);
  if (n == null) {
    return const SmsCompose(refus: SmsRefus('SMS_NUMERO_INVALIDE', 'Le numéro n’est pas un numéro de téléphone reconnu.', 'Saisir le numéro avec ou sans indicatif (+229).'));
  }
  final nomRetire = modele.contains('{{nom}}');
  var t = modele.replaceAll('{{nom}}', '');
  final valeurs = {'{{clinique}}': clinique, '{{telephone}}': telephone, '{{date}}': date, '{{rdv}}': rdv};
  for (final e in valeurs.entries) {
    if (!t.contains(e.key)) continue;
    final v = e.value;
    if (v == null || v.trim().isEmpty) {
      return SmsCompose(
          numero: n,
          refus: SmsRefus('SMS_VARIABLE_MANQUANTE', 'Le modèle porte ${e.key} mais aucune valeur n’est fournie.', 'Renseigner la valeur demandée avant de composer le SMS.'),
          nomRetire: nomRetire);
    }
    t = t.replaceAll(e.key, v.trim());
  }
  // Le nom retiré laisse « Bonjour , » : la ponctuation et les espaces se resserrent.
  // (La typographie française garde son espace avant « ? », « ! », « : » et « ; ».)
  t = t.replaceAllMapped(RegExp(r'[ \t]+([,.])'), (m) => m[1]!).replaceAll(RegExp(r'[ \t]{2,}'), ' ').replaceAll(RegExp(r'^[ \t,]+'), '').trim();
  final refus = smsControler(numero: n, texte: t, slogan: slogan);
  return SmsCompose(numero: n, texte: t, refus: refus, nomRetire: nomRetire);
}
