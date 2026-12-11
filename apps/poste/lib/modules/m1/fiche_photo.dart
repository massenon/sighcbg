import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../documents/service_fichiers.dart';
import '../../donnees/magasin.dart';
import '../../shell/contexte_ecran.dart';

/// LA PHOTOGRAPHIE DU PATIENT (Direction, 06/12/2026, fiche patient « identité & contacts ») : le dernier document numérisé ACTIF du type « Photo du patient »
/// ([patTypeDocumentPhoto]) qui porte un fichier. Elle se dépose à « Documents numérisés » (même dépôt, même empreinte, même archivage) : aucun second stockage.
Fiche? photoPatient(Magasin m, Fiche p) {
  Fiche? r;
  for (final d in m.collection('documentsPatient').actives) {
    if (d['patientId'] != p['id'] || d['type'] != patTypeDocumentPhoto || docScan(d) == null) continue;
    if (r == null || '${d['date'] ?? ''}'.compareTo('${r['date'] ?? ''}') > 0) r = d;
  }
  return r;
}

/// L'avatar de la fiche : la photo quand elle est déposée et lisible par le profil, sinon les initiales. Une photo illisible (fichier absent chez la mère) ne bloque
/// rien : les initiales restent.
class PhotoPatient extends StatefulWidget {
  const PhotoPatient(this.patient, {super.key, required this.initiales, required this.lisible, this.taille = 48});
  final Fiche patient;
  final String initiales;
  final bool lisible;
  final double taille;

  @override
  State<PhotoPatient> createState() => _PhotoPatientState();
}

class _PhotoPatientState extends State<PhotoPatient> {
  Future<Uint8List?>? _octets;
  String? _sha;

  Future<Uint8List?> _charger(Magasin m, Fiche doc) async {
    try {
      return await ServiceFichiers.de(m).lire(famille: docFamillePatient, fiche: doc, action: 'Consultation de la photo du patient');
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final doc = widget.lisible ? photoPatient(c.magasin, widget.patient) : null;
    final sha = doc == null ? null : '${docScan(doc)?['sha256']}';
    if (sha != _sha) {
      _sha = sha;
      _octets = doc == null ? null : _charger(c.magasin, doc);
    }
    final t = widget.taille;
    final repli = Container(
        width: t,
        height: t,
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: JetonsShell.navy900, shape: BoxShape.circle),
        child: Text(widget.initiales, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)));
    if (_octets == null) return repli;
    return FutureBuilder<Uint8List?>(
        future: _octets,
        builder: (_, s) => s.data == null
            ? repli
            : ClipOval(
                child: Image.memory(s.data!,
                    width: t, height: t, fit: BoxFit.cover, semanticLabel: 'Photographie du patient', errorBuilder: (_, __, ___) => repli)));
  }
}
