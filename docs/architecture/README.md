# Architecture

> Index général de la documentation : [`../README.md`](../README.md).

- **`DICTIONNAIRE-DONNEES.md`** — les 139 tables PostgreSQL de tous les modules (engendré depuis le prototype ; schéma : `packages/schema/postgres/0001_modules.sql`).
- **`ARCHITECTURE-CIBLE.md`** — la cible : postes autonomes hors ligne, hub de clinique en étoile,
  synchronisation par journal d'opérations, sécurité, MECeF, sauvegarde, trajectoire, arbitrages.

## Décisions (ADR)

| N° | Titre | Statut |
|---|---|---|
| [ADR-0001](adr/ADR-0001-local-first-hub-etoile.md) | Postes autonomes hors ligne, hub en étoile, journal d'opérations | proposé |
| [ADR-0002](adr/ADR-0002-monorepo.md) | Monorepo npm : apps et packages partagés | accepté |
| [ADR-0003](adr/ADR-0003-stack-poste-hub-mobile.md) | Un seul langage, Dart : poste Windows/Linux et smartphone en Flutter, hub en Dart, règles partagées ; boîtier MECeF physique | proposé |
| ADR-0004 | Moteur de synchronisation (PowerSync / ElectricSQL / maison) — après le banc de validation d'ADR-0003 | à écrire |
| [ADR-0005](adr/ADR-0005-laravel-api-flutter-poste-pwa.md) | Poste mère Flutter, relais en ligne opaque (Laravel, cPanel), mobile minimal par le relais, accès distant par indicateurs ; **réévalue ADR-0003** | proposé |
| [ADR-0007](adr/ADR-0007-indicateurs-agreges-non-nominatifs-au-relais.md) | Le relais voit désormais des agrégats non nominatifs, publiés sur interrupteur ouvert, jamais de détail ; précise ADR-0005 | accepté |
| [ADR-0009](adr/ADR-0009-sms-par-le-relais.md) | Les SMS partent par le relais, composés par la mère (aucun contenu médical), effacés après envoi, plafond quotidien, tâche planifiée ; précise ADR-0005 et ADR-0007 | proposé |
| [ADR-0010](adr/ADR-0010-fileuls-par-le-relais.md) | Les postes fileuls parlent à la mère par le relais (canal chiffré des téléphones, clé par appareil) ; le réseau local devient un accélérateur optionnel (`sync.cheminFileul`) ; précise ADR-0001 et ADR-0005 | proposé |

Nouvelle décision : `/adr`.
