-- ADR-072 — aviso leve em 1.41.0 e bloqueio em 1.40.0.
-- A comparação ignora o que vem depois de +. Quem já está em 1.41.0
-- não vê aviso. Quem está em 1.40.0 vê o sheet. Abaixo de 1.40.0 bloqueia.
-- store_url não muda. A tabela permanece.

update public.app_release_policy
set min_version = '1.40.0',
    latest_version = '1.41.0',
    updated_at = now()
where platform in ('ios', 'android');
