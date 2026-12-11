# Essais locaux (jamais la production)

Aucun secret. Tout tourne sur 127.0.0.1 : relais PHP jetable (SQLite temporaire, secret d'essai), fausse passerelle SMS, faux serveur SMTP. Ne jamais pointer vers le relais de production.
Les tests Dart de `dart/` sont copiés par les lanceurs dans `packages/sync_dart/test/` (ou `apps/poste/test/`) sous le préfixe `zz_`, lancés, puis retirés. Sorties dans `sortie/` (ignorable).

| Script | Ce qu'il éprouve |
|---|---|
| `python satisfaction_navigateur.py` | Réponse d'enquête déposée depuis Chrome (Playwright, Pixel 7 émulé) : captures, enveloppe opaque au relais, relève et déchiffrement par la mère de test |
| `python lancer_dart.py essai_local_sms sortie/sms` | Mère -> relais (pilote `http`) -> fausse passerelle : rappel de rendez-vous automatique et manuel, « résultat disponible » (refusé), cron `relais:sms-envoyer`, effacement, audit |
| `python smtp_courriel.py` | Courriels du relais (test SMTP, coffre de clé) vers un faux SMTP local : From, Reply-To, objet, corps |
| `python essai_adresse_relais.py [adresse]` | Adresse du relais proposée à l'activation de la mère : graine de test et cas `/RELAIS=` |

Prérequis : PHP 8.2+, `apps/web/vendor`, Dart/Flutter, Python avec `playwright` (Chrome ou Edge installé, sinon `playwright install chromium`).
