-- Story do Resultado (ADR-075): JSON só com as linhas desligadas.
-- Null = as cinco linhas visíveis (produto, ganho, de/para, retorno, marca).

ALTER TABLE public.marketing_cases
  ADD COLUMN IF NOT EXISTS story_linhas_json TEXT;

COMMENT ON COLUMN public.marketing_cases.story_linhas_json IS
  'JSON só com as linhas da story do Resultado desligadas (false). Null = todas visíveis. Não entra no relatório HTML nem no pin.';
