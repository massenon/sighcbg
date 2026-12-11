/// LE CONTACT DE L'ÉDITEUR PAR LE RELAIS (décision de l'utilisateur du 11/12/2026).
///
/// Un poste remet sa demande (message ou anomalie, pièce jointe facultative) à la mère : un fileul par le canal local chiffré (`POST /sync/contact-editeur`, jeton
/// d'appareil) ou par sa boîte chiffrée du relais (même route, servie par `fichierParRelais`) ; le poste de la mère par `POST /admin/contact-editeur` (secret
/// d'administration). La mère REJOUE le contrôle de forme du domaine (`accControlerChargeContact`), puis dépose la demande au relais à `POST /mere/contact-editeur`
/// (secret de la mère + signature du corps exact, comme les SMS). Le relais l'envoie par SA messagerie à l'adresse de SON `.env` : ni la mère ni le poste ne choisissent
/// le destinataire. La mère ne garde rien du contenu.
library;

import 'package:sigh_domaine/sigh_domaine.dart' show accControlerChargeContact;

import 'commun.dart';
import 'mere.dart';

/// Rend la réponse du relais (`{envoye: true, rejeu: bool}`) ; lève un [Err] nommé sinon (relais non configuré ou injoignable, refus du relais transmis tel quel).
Future<Map<String, Object?>> relayerContactEditeur(Mere mere, Map<String, Object?> b) async {
  final c = b['contact'];
  final defaut = accControlerChargeContact(c);
  if (defaut != null) throw Err(422, 'contact_invalide', defaut, {'geste': 'Mettre à jour ce poste (la même version que la mère)'});
  if (!mere.pont.actif) {
    throw Err(409, 'relais_non_configure', 'Aucun relais n’est configuré sur la mère : la demande attend sur le poste.', {'geste': 'Renseigner l’adresse du relais à l’activation de la mère'});
  }
  try {
    return await mere.pont.rel('POST', '/mere/contact-editeur', {'contact': c}, true);
  } on Err catch (e) {
    if (e.code == 'mere_requise') {
      throw Err(502, 'secret_invalide', 'Le relais refuse le secret de la mère.', {'geste': 'Vérifier que le secret de la mère est le même que RELAIS_SECRET_MERE du relais'});
    }
    rethrow;
  } catch (_) {
    throw Err(503, 'relais_injoignable', 'Le relais est injoignable depuis la mère : la demande attend sur le poste.', {'geste': 'Elle repartira seule au retour du réseau'});
  }
}
