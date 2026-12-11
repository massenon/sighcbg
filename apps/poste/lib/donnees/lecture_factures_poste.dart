import 'package:sigh_domaine/sigh_domaine.dart' as d;

import 'magasin.dart';

/// LA LECTURE DU REGISTRE DES FACTURES AU POSTE (Direction, 06/12/2026) : le lecteur du domaine ([d.LecteurFactures]) nourri des référentiels du magasin. Le service
/// d'une ligne, le caissier d'un versement, le filtre combiné et ses totaux se lisent là ; rien n'est décidé ici.
d.LecteurFactures lecteurFactures(Magasin m) => d.LecteurFactures(d.ReferentielsFactures(
      actes: m.collection('actes').toutes,
      naturesFacture: m.collection('naturesFacture').toutes,
      consultations: m.collection('consultations').toutes,
      admissions: m.collection('admissions').toutes,
      versements: m.collection(d.colVersements).toutes,
      sessionsCaisse: m.collection(d.colSessionsCaisse).toutes,
    ));

/// La NOUVELLE facture avec le service de chacune de ses lignes posé (`serviceLigne`), d'après les référentiels du jour de l'émission : à passer à l'insertion. Le champ
/// est distinct de `service` et de `secteur`, que la cascade de prise en charge lit : aucune répartition ne change.
Fiche avecServiceDesLignes(Magasin m, Fiche facture) => lecteurFactures(m).avecServiceDesLignes(facture);
