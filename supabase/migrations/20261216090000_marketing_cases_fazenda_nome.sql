-- Fazenda digitada na ficha do case (ADR-076).
-- Null em case antigo: o relatório usa só produtor_fazenda nesse trecho.
-- Não é lookup do polígono.

ALTER TABLE public.marketing_cases
  ADD COLUMN IF NOT EXISTS fazenda_nome TEXT;

COMMENT ON COLUMN public.marketing_cases.fazenda_nome IS
  'Nome da fazenda digitado na ficha do case. Null em case antigo. Não vem do polígono.';
