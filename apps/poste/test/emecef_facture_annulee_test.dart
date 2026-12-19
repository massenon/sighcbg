import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/donnees/config_emecef_poste.dart';
import 'package:sigh_poste/donnees/emecef_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/sync/config_pair.dart';

/// UNE FACTURE ANNULÉE NE SE TRANSMET PAS (Direction, 06/12/2026 ; 07/12/2026) : annulée avant sa normalisation, refus nommé et aucun appel ; annulée pendant l'ouverture de la
/// demande, la demande est annulée à l'e-MCF (jamais confirmée) ; annulée pendant la confirmation, la DGI a signé : la pièce est normalisée et son annulation passe par l'avoir.
/// Données fictives ; le jeton n'apparaît jamais en clair.
const jeton = 'eyJhbGciOiJIUzI1NiJ9.JETON-SECRET-A-NE-JAMAIS-VOIR.sig';
final auj = DateTime(2026, 12, 7, 10, 0);

Magasin magasin() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

void configurer(Magasin m) {
  final s = serviceParametres(m, auteur: () => 'Administrateur');
  for (final e in {
    d.mecefCleMode: 'emecef',
    d.mecefCleEmecefIfu: '9999999999999',
    d.mecefCleEmecefAdresseApi: 'https://api.exemple.test',
    d.mecefCleEmecefGroupeTaxe: 'A',
  }.entries) {
    expect(s.regler(e.key, e.value, d.parametreDateIso(auj), motif: 'essai').ok, isTrue);
  }
}

/// Une facture à crédit patient : rien d'encaissé, normalisée dès l'émission.
Map<String, Object?> venteACredit(Magasin m, [Map<String, Object?> plus = const {}]) => m.collection('factures').inserer({
      'numero': 'FN-TEST-CR',
      'montantTTC': 10000,
      'partPatient': 10000,
      'montantPaye': 0,
      'reliquat': 10000,
      'statutPaiement': 'impayee',
      'statutMecef': 'en_attente',
      'statut': 'actif',
      'modePaiement': 'especes',
      'lignes': [
        {'id': 'L1', 'designation': 'Consultation', 'quantite': 1, 'prixUnitaire': 10000, 'montant': 10000, 'partAssureur': 0, 'partPatient': 10000}
      ],
      ...plus,
    }, prefixe: 'FAC').fiche;

http.Client dgi(List<String> trace, {void Function(http.Request)? surRequete}) => MockClient((req) async {
      trace.add('${req.method} ${req.url.path}');
      surRequete?.call(req);
      if (req.method == 'POST') return http.Response(jsonEncode({'uid': 'u-42', 'total': 10000}), 200);
      return http.Response(jsonEncode({'codeMECeFDGI': 'AAAA-BBBB-CCCC-DDDD', 'qrCode': 'F;9999999999999;AAAA', 'nim': 'TC01000001', 'dateTime': '2026-12-07T10:00:03', 'counters': '12/34 FV'}), 200);
    });

void main() {
  late Directory dos;
  late Magasin m;
  setUp(() {
    dos = Directory.systemTemp.createTempSync('emecef_annulee_');
    EtatEmecefPoste.dossier = dos.path;
    ConfigPairPoste.cleLocale = List<int>.generate(32, (i) => i + 1);
    m = magasin();
    configurer(m);
    ConfigEmecefPoste.ecrireJeton(dos.path, jeton);
  });
  tearDown(() {
    EtatEmecefPoste.dossier = null;
    ConfigPairPoste.cleLocale = null;
    dos.deleteSync(recursive: true);
  });

  test('annulée AVANT la transmission : refus nommé, aucun appel, la pièce reste « Sans objet »', () async {
    final f = venteACredit(m, {'annulee': true, 'statutMecef': 'sans_objet'});
    final trace = <String>[];
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: dgi(trace));
    expect(r.refus!.code, codeMecefFactureAnnulee);
    expect(r.refus!.geste, isNotEmpty);
    expect(trace, isEmpty);
    final p = m.collection('factures').parId(f['id'])!;
    expect(p['statutMecef'], 'sans_objet', reason: 'jamais « rejeté » : la DGI n’a rien refusé');
    expect(p['numeroMecef'], isNull);
  });

  test('une demande déjà OUVERTE d’une facture annulée est annulée à l’e-MCF, jamais confirmée', () async {
    final f = venteACredit(m, {'annulee': true, 'statutMecef': 'sans_objet', 'uidMecef': 'u-42', 'etapeMecef': 'ouverte'});
    final trace = <String>[];
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: dgi(trace));
    expect(r.refus!.code, codeMecefFactureAnnulee);
    expect(trace, ['PUT /api/invoice/u-42/cancel']);
    final p = m.collection('factures').parId(f['id'])!;
    expect([p['statutMecef'], p['etapeMecef'], p['codeMecefDgi']], ['sans_objet', 'annulee', null]);
  });

  test('annulée PENDANT l’ouverture de la demande : la demande est annulée, pas confirmée', () async {
    final f = venteACredit(m);
    final trace = <String>[];
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: dgi(trace, surRequete: (req) {
      if (req.method == 'POST') m.collection('factures').mettreAJour(f['id'], {'annulee': true, 'statutMecef': 'sans_objet'});
    }));
    expect(r.refus!.code, codeMecefFactureAnnulee);
    expect(trace, ['POST /api/invoice', 'PUT /api/invoice/u-42/cancel']);
    expect(m.collection('factures').parId(f['id'])!['statutMecef'], 'sans_objet');
  });

  test('annulée PENDANT la confirmation : la DGI a signé, la pièce est normalisée (immuable) et son annulation passe par l’avoir', () async {
    final f = venteACredit(m);
    final trace = <String>[];
    final r = await transmettreEmecef(m, '${f['id']}', maintenant: auj, client: dgi(trace, surRequete: (req) {
      if (req.url.path.endsWith('/confirm')) m.collection('factures').mettreAJour(f['id'], {'annulee': true, 'statutMecef': 'sans_objet'});
    }));
    expect(r.refus!.code, codeMecefAnnuleeApresConfirmation);
    expect(r.refus!.geste, contains('avoir'));
    final p = m.collection('factures').parId(f['id'])!;
    expect([p['statutMecef'], p['codeMecefDgi'], p['avoirRequis']], ['valide', 'AAAA-BBBB-CCCC-DDDD', true]);
    // Le circuit existant : l'annulation d'une pièce normalisée émet l'avoir MECeF du total.
    final op = d.enregistrerOperation(
        saisie: {'factureId': f['id'], 'nature': 'Annulation', 'date': '2026-12-07', 'montant': 10000, 'motif': 'Doublon', 'autorisePar': 'Direction'},
        facture: p,
        remboursements: const [],
        idAvoir: 'AVR1',
        jour: '2026-12-07',
        utilisateur: 'Essai');
    expect(op.avoir!.avoir['statutMecef'], 'en_attente');
    expect(op.avoir!.avoir['montant'], 10000);
    expect(jsonEncode(m.collection('factures').toutes), isNot(contains('JETON-SECRET')));
    expect(jsonEncode(m.collection('audit').toutes), isNot(contains('JETON-SECRET')));
  });
}
