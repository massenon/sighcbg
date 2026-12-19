import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/version_poste.dart';
import 'package:sigh_poste/sync/contact_editeur.dart';
import 'package:sigh_poste/sync/file_courriels.dart';

/// Contact de l'éditeur par le relais (11/12/2026) : la FILE des demandes (écrite sur disque, hors ligne elle attend et repart), la charge remise au transport (pièce jointe,
/// aucun destinataire), les refus définitifs, et la version du poste alignée sur le `pubspec.yaml`.
void main() {
  late Directory d;
  final png = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 7, 7, 7];

  setUp(() {
    d = Directory.systemTemp.createTempSync('contact-editeur-');
    EtatContactEditeur.dossier = d.path;
  });
  tearDown(() {
    EtatContactEditeur.oublierFilesPourTests();
    EtatContactEditeur.transport = null;
    EtatContactEditeur.dossier = null;
    d.deleteSync(recursive: true);
  });

  MessageCourriel mettreEnFile(FileCourriels f) {
    final charge = accChargeContact(
        id: 'c0001-SUP-2026-0001', reference: 'SUP-2026-0001', type: 'anomalie', objet: 'Anomalie — M8', description: 'Texte', etapes: null, module: 'M8',
        auteur: 'Agent fictif', clinique: 'Clinique fictive', logiciel: 'SIGH', version: versionPoste, poste: 'P1', date: '2026-12-11')
      ..remove('piece');
    return f.ajouter(
        destinataire: 'editeur', sujet: 'Anomalie — M8', corps: jsonEncode(charge), reference: 'SUP-2026-0001', immediat: false,
        piece: {'nom': 'capture.png', 'mime': 'image/png', 'taille': png.length, 'b64': base64.encode(png)});
  }

  test('hors ligne : la demande ATTEND (motif nommé, prochain essai), survit au redémarrage, puis part au retour du réseau ; le contenu de la pièce quitte alors la file', () async {
    Map<String, Object?>? recu;
    EtatContactEditeur.transport = (c) async => (503, <String, Object?>{'code': 'mere_injoignable', 'motif': 'La mère ne répond pas.'});
    final f = EtatContactEditeur.file!;
    final m = mettreEnFile(f);
    await f.essayer(m.id);
    expect(f.message(m.id)!.etat, 'en_file');
    expect(f.message(m.id)!.etapeEchec, 'mere_injoignable');
    expect(f.message(m.id)!.prochainEssaiLe, isNotNull);
    expect(EtatContactEditeur.libelle(f.message(m.id)!), accTransmissionEnAttente);
    expect(File('${d.path}/${EtatContactEditeur.nomFichier}').existsSync(), isTrue, reason: 'écrite sur disque avant tout essai');

    // Redémarrage du poste : la file relue du disque garde la demande et sa pièce.
    EtatContactEditeur.oublierFilesPourTests();
    final f2 = EtatContactEditeur.file!;
    final m2 = f2.message(m.id)!;
    expect(m2.piece!['b64'], base64.encode(png));

    // Retour du réseau.
    EtatContactEditeur.transport = (c) async {
      recu = c;
      return (200, <String, Object?>{'envoye': true});
    };
    m2.prochainEssaiLe = DateTime.now().subtract(const Duration(seconds: 1));
    await f2.traiter();
    expect(f2.message(m.id)!.etat, 'parti');
    expect(EtatContactEditeur.libelle(f2.message(m.id)!), accTransmissionEnvoyee);
    expect(recu!['piece'], {'nom': 'capture.png', 'mime': 'image/png', 'b64': base64.encode(png)});
    expect(accControlerChargeContact(recu), isNull, reason: 'la charge est celle du schéma fermé');
    expect(recu!.containsKey('destinataire'), isFalse, reason: 'le poste ne choisit jamais le destinataire');
    expect(f2.message(m.id)!.piece!.containsKey('b64'), isFalse, reason: 'copie de transit retirée après envoi');
    expect(f2.message(m.id)!.piece!['nom'], 'capture.png');
  });

  test('refus définitif (forme refusée) : refusée tout de suite, avec le motif ; « Renvoyer » la remet en file', () async {
    EtatContactEditeur.transport = (c) async => (422, <String, Object?>{'code': 'contact_invalide', 'motif': 'Demande non conforme.', 'geste': 'Mettre à jour le poste'});
    final f = EtatContactEditeur.file!;
    final m = mettreEnFile(f);
    await f.essayer(m.id);
    expect(f.message(m.id)!.etat, 'echec_definitif');
    expect(f.message(m.id)!.essais, 1);
    expect(f.message(m.id)!.detailEchec, contains('Demande non conforme.'));
    expect(EtatContactEditeur.libelle(f.message(m.id)!), accTransmissionRefusee);
    f.renvoyer(m.id);
    expect(f.message(m.id)!.etat, 'en_file');
  });

  test('adresse non renseignée au relais (409) : la demande attend, elle n’est pas refusée', () async {
    EtatContactEditeur.transport = (c) async => (409, <String, Object?>{'code': 'contact_non_configure', 'motif': 'Adresse non renseignée.'});
    final f = EtatContactEditeur.file!;
    final m = mettreEnFile(f);
    await f.essayer(m.id);
    expect(f.message(m.id)!.etat, 'en_file');
  });

  test('poste relié à rien : la demande attend en le disant', () async {
    final f = EtatContactEditeur.file!;
    final m = mettreEnFile(f);
    await f.essayer(m.id);
    expect(f.message(m.id)!.etat, 'en_file');
    expect(f.message(m.id)!.detailEchec, contains('ni à la mère ni au relais'));
  });

  test('la version par défaut du poste est celle du pubspec.yaml', () {
    final v = RegExp(r'^version:\s*(\d+\.\d+\.\d+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(versionPoste, v);
    expect(dateConstructionPoste, isEmpty, reason: 'sans --dart-define, construction de développement');
  });
}
