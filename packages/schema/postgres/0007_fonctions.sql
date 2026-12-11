-- =============================================================================
-- SIGH-CBG — les FONCTIONS des agents, administrables (Direction, 25/11/2026), onglet « Fonctions » de l'Organisation.
-- Une fiche par fonction : `code` (identifiant stable que le dossier de l'agent porte), `libelle`. Elle complète, renomme ou archive une fonction de départ du domaine.
-- Collection de configuration synchronisée ; RG-14 : `statut = 'archive'`, jamais de DELETE. Migration à part : 0001 est engendrée, on n'y écrit pas à la main.
-- =============================================================================
CREATE TABLE IF NOT EXISTS "cfg"."fonctions" (
  "id" text PRIMARY KEY,
  "code" text,
  "statut" text,
  "libelle" text,
  "extra" jsonb
);
COMMENT ON TABLE "cfg"."fonctions" IS 'Collection « fonctions » — Configuration';
CREATE INDEX IF NOT EXISTS "ix_fonctions_code" ON "cfg"."fonctions" ("code");
CREATE INDEX IF NOT EXISTS "ix_fonctions_statut" ON "cfg"."fonctions" ("statut");
