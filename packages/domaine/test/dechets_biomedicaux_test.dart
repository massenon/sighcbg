import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Déchets biomédicaux (M10, `m10-dechets-biomedicaux`, 11/12/2026) : pesées, alerte de stockage 24/48/72 h, filière, décompte au tarif SAISI.
void main() {
  FicheDasri lot({String filiere = dasriFilierePrestataire, String? traiteLe = '2026-12-10T09:00:00', String collecteLe = '2026-12-09T08:00:00', String? bd}) => {
        'numero': 'DASRI-2026-00001',
        'date': collecteLe.substring(0, 10),
        'service': 'Maternité',
        'collecteLe': collecteLe,
        'nbBoitesPct': 2,
        'kgPct': 3.5,
        'kgMous': 10,
        'kgAnatomiques': 0,
        'qteChimiques': 2,
        'uniteChimiques': 'L',
        'filiere': filiere,
        'prestataire': filiere == dasriFilierePrestataire ? 'Prestataire A' : '',
        if (traiteLe != null) 'traiteLe': traiteLe,
        if (bd != null) 'bdNumero': bd,
      };

  test('numéro DASRI-AAAA-NNNNN', () => expect(dasriNumeroSuivant('2026-12-11', const []), 'DASRI-2026-00001'));

  test('poids en kg : les chimiques en litres n’y entrent pas', () {
    expect(dasriPoidsKg(lot()), 13.5);
    expect(dasriPoidsKg({...lot(), 'uniteChimiques': 'kg'}), 15.5);
    expect(dasriTypesPresents(lot()), ['PCT', 'Mous', 'Chimiques']);
  });

  test('états', () {
    expect(dasriEtat(lot()), dasriTraite);
    expect(dasriEtat(lot(traiteLe: null)), dasriAttenteEnlevement);
    expect(dasriEtat(lot(filiere: dasriFiliereIncinerateur, traiteLe: null)), dasriCollecte);
  });

  test('alerte de stockage 24/48/72 h, éteinte une fois traité', () {
    final l = lot(traiteLe: null, collecteLe: '2026-12-08T08:00:00');
    expect(dasriNiveauAlerte(l, DateTime.parse('2026-12-08T20:00:00')), 0);
    expect(dasriNiveauAlerte(l, DateTime.parse('2026-12-09T09:00:00')), 1);
    expect(dasriNiveauAlerte(l, DateTime.parse('2026-12-10T09:00:00')), 2);
    expect(dasriNiveauAlerte(l, DateTime.parse('2026-12-11T09:00:00')), 3);
    expect(dasriNiveauAlerte(lot(), DateTime.parse('2026-12-20T09:00:00')), 0);
  });

  test('saisie : refus nommés', () {
    expect(dasriRefusSaisie(lot()), isNull);
    expect(dasriRefusSaisie({...lot(), 'service': ''})!.code, 'DASRI_SERVICE');
    expect(dasriRefusSaisie({'service': 'X', 'filiere': dasriFiliereIncinerateur})!.code, 'DASRI_VIDE');
    expect(dasriRefusSaisie({...lot(), 'kgMous': -1})!.code, 'DASRI_NEGATIF');
    expect(dasriRefusSaisie({...lot(), 'kgPct': 0})!.code, 'DASRI_PCT_POIDS');
    expect(dasriRefusSaisie({...lot(), 'uniteChimiques': ''})!.code, 'DASRI_UNITE');
    expect(dasriRefusSaisie({...lot(), 'filiere': ''})!.code, 'DASRI_FILIERE');
    expect(dasriRefusSaisie({...lot(), 'prestataire': ''})!.code, 'DASRI_PRESTATAIRE');
  });

  test('traitement : cycle et température, ou numéro d’enlèvement', () {
    final inc = lot(filiere: dasriFiliereIncinerateur, traiteLe: null);
    expect(dasriRefusTraitement(inc, {})!.code, 'DASRI_CYCLE');
    expect(dasriRefusTraitement(inc, {'cycle': 'C12'})!.code, 'DASRI_TEMPERATURE');
    expect(dasriRefusTraitement(inc, {'cycle': 'C12', 'temperature': 850}), isNull);
    expect(dasriRefusTraitement(lot(traiteLe: null), {})!.code, 'DASRI_ENLEVEMENT');
    expect(dasriRefusTraitement(lot(), {'numeroEnlevement': 'E1'})!.code, 'DASRI_DEJA_TRAITE');
  });

  test('décompte : poids × tarif SAISI, jamais supposé', () {
    final lots = [lot(), {...lot(), 'numero': 'DASRI-2026-00002'}, lot(bd: 'BD-2026-0001'), lot(traiteLe: null)];
    expect(dasriDecompte(lots, 'Prestataire A', null).refus!.code, 'DASRI_TARIF');
    expect(dasriDecompte(lots, 'Prestataire B', 500).refus!.code, 'DASRI_DECOMPTE_VIDE');
    final d = dasriDecompte(lots, 'Prestataire A', 500).decompte!;
    expect(d.lots.length, 2);
    expect(d.poidsKg, 27);
    expect(d.montantHt, 13500);
  });

  test('indicateurs', () {
    final i = dasriIndicateurs([lot(), lot(traiteLe: null, collecteLe: '2026-12-01T08:00:00'), lot(bd: 'BD-1')], DateTime.parse('2026-12-11T08:00:00'));
    expect(i.nb, 3);
    expect(i.enStockage, 1);
    expect(i.alertes, 1);
    expect(i.aPayer, 1);
  });

  test('les seuils de stockage sont un RÉGLAGE DATÉ : lus, validés, et une valeur illisible retombe sur la semence', () {
    expect(dasriSeuilsDe(null), [24, 48, 72]);
    expect(dasriSeuilsDe('12; 36'), [12, 36]);
    expect(dasriSeuilsDe('48,24'), [24, 48, 72], reason: 'non croissant');
    expect(dasriSeuilsDe('0,24'), [24, 48, 72], reason: 'non positif');
    expect(dasriSeuilsDe('abc'), [24, 48, 72]);
    final d = dasriDefinitionsParametres().single;
    expect(d.cle, dasriCleSeuilsStockage);
    expect(d.defaut, dasriSeuilsStockageSemence);
    expect(d.source, contains('Proposition à valider'));
    expect(definitionsParametres.any((x) => x.cle == dasriCleSeuilsStockage), isTrue, reason: 'versé au registre des paramètres');
    final l = lot(traiteLe: null, collecteLe: '2026-12-08T09:00:00');
    expect(dasriNiveauAlerte(l, DateTime.parse('2026-12-08T22:00:00'), seuils: dasriSeuilsDe('12,36')), 1);
    expect(dasriNiveauAlerte(l, DateTime.parse('2026-12-09T22:00:00'), seuils: dasriSeuilsDe('12,36')), 2);
  });
}
