-- Diagnóstico de perfil de atendimento (consultoria / clients).
-- Produção teve patch manual 20261126084043 (mesmo SQL); revertido no histórico — canônico é esta versão.
alter table public.clients
  add column if not exists perfil_dominante text,
  add column if not exists perfil_secundario text,
  add column if not exists perfil_pontos_a integer,
  add column if not exists perfil_pontos_b integer,
  add column if not exists perfil_pontos_c integer,
  add column if not exists perfil_pontos_d integer,
  add column if not exists perfil_atualizado_em timestamptz;

notify pgrst, 'reload schema';