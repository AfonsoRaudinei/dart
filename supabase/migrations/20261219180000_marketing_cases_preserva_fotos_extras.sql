-- ADR-081: app antigo não conhece `fotos_extras` e, ao salvar um case, regrava
-- `avaliacoes_json` sem a chave. Este gatilho repõe as fotos da comparação de
-- mesmo id. App novo sempre envia a chave (lista vazia = apagou de propósito).
-- Idempotente. Não altera linhas existentes.

CREATE OR REPLACE FUNCTION public.marketing_cases_preserva_fotos_extras()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  antigo jsonb;
  novo jsonb;
  mesclado jsonb;
BEGIN
  antigo := OLD.avaliacoes_json::jsonb;
  novo := NEW.avaliacoes_json::jsonb;
  IF jsonb_typeof(antigo) IS DISTINCT FROM 'array'
     OR jsonb_typeof(novo) IS DISTINCT FROM 'array' THEN
    RETURN NEW;
  END IF;

  SELECT jsonb_agg(
           CASE
             WHEN jsonb_typeof(n.item) = 'object'
                  AND NOT jsonb_exists(n.item, 'fotos_extras')
                  AND a.extras IS NOT NULL
             THEN n.item || jsonb_build_object('fotos_extras', a.extras)
             ELSE n.item
           END
           ORDER BY n.ordem
         )
    INTO mesclado
    FROM jsonb_array_elements(novo) WITH ORDINALITY AS n(item, ordem)
    LEFT JOIN LATERAL (
      SELECT o.item -> 'fotos_extras' AS extras
        FROM jsonb_array_elements(antigo) AS o(item)
       WHERE o.item ->> 'id' = n.item ->> 'id'
         AND o.item ->> 'id' <> ''
         AND jsonb_typeof(o.item -> 'fotos_extras') = 'array'
       LIMIT 1
    ) AS a ON true;

  IF mesclado IS DISTINCT FROM novo AND mesclado IS NOT NULL THEN
    NEW.avaliacoes_json := mesclado::text;
  END IF;
  RETURN NEW;
EXCEPTION
  -- JSON malformado nunca impede o consultor de salvar.
  WHEN data_exception THEN
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_marketing_cases_preserva_fotos_extras
  ON public.marketing_cases;

CREATE TRIGGER trg_marketing_cases_preserva_fotos_extras
  BEFORE UPDATE OF avaliacoes_json ON public.marketing_cases
  FOR EACH ROW
  WHEN (
    NEW.avaliacoes_json IS DISTINCT FROM OLD.avaliacoes_json
    AND OLD.avaliacoes_json IS NOT NULL
    AND NEW.avaliacoes_json IS NOT NULL
  )
  EXECUTE FUNCTION public.marketing_cases_preserva_fotos_extras();
