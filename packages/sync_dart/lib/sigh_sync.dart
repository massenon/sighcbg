/// Moteur de synchronisation SIGH-CBG (repris de SIGH-CBG) : poste mère, poste fileul, mobile.
library;

export 'src/commun.dart' show arg, uuid7, Err, versionProtocole;
export 'src/mere.dart' show Mere, ConfigMere;
// La demande d'accès d'un poste fileul non appairé (24/11/2026) : le canal chiffré, la file de la mère, le client du poste.
export 'src/demande_acces.dart' show DemandesAccesMere, DemandeAccesLocale, ClientDemandeAcces, RefusDemandeAcces, PaireAcces, accesEmpreinteLisible, accesNormaliserEmpreinte, accesKid, accesVersion, accesNormaliserAdresse, accesAdresseValide, accesOrigineRelais, accesJetonSuivi;
export 'src/fileul.dart' show Fileul, ConfigFileul;
// LE CANAL LOCAL CHIFFRÉ (10/12/2026) : un appel d'appareil « brut » dans l'enveloppe du canal (outils et essais).
export 'src/canal_local.dart' show appelCanalLocal, cheminCanalLocal, codeEnveloppeRequise;
export 'src/maj_mere.dart' show schemaDeLaMere, deploiementEnCours, declarerDeploiement, verdictEcartMere, marquerSchemaMere, etatMiseAJourMere, controlerEcartFileul;
export 'src/mobile.dart' show Mobile, ConfigMobile;
export 'src/pair.dart' show FileulPair, ConfigPair;
export 'src/smtp.dart' show ConfigSmtp, EtapeSmtp, ResultatSmtp, envoyerSmtp;
export 'src/fichiers.dart' show StockFichiers, ClientFichiers, ScelleFichiers, AppelMere, tailleBloc;
// La sauvegarde hors site (lot BAK, ADR-0008) : blocs opaques chiffrés par la clé de la clinique, relais web ou dossier distant monté, restauration vérifiée avant d'écrire.
export 'src/sauvegarde_horssite.dart'
    show
        ErreurSauvegarde,
        BlocScelle,
        ChiffreurSauvegarde,
        DestinationSauvegarde,
        DestinationRelais,
        DestinationDossier,
        ElementASauver,
        ElementIllisible,
        IndexBlocs,
        ResultatDepot,
        ResultatRestauration,
        sauvegarderHorsSite,
        restaurerHorsSite,
        controlerHorsSite;

// L'export complet portable (décision 12, 17/11/2026) : un fichier, un manifeste lisible sans clé, un contenu chiffré par la clé de la clinique, vérifiable sans écrire.
export 'src/export_portable.dart' show ContenuExport, ExportPortable, RapportVerification, RapportImportMere, extraireMere, importerMereDansCibleNeuve, gardeSchemaDepot, tablesDuDepot;
