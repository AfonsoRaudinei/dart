-- Visitas e agenda sem área passam a subir para o servidor.
--
-- NÃO está em `migrations/` de propósito: `supabase db push` não aplica.
-- Produção só com aprovação.
--
-- Problema: o app guarda visita sem área (troca de fazenda zera `area_id`) e
-- evento de agenda sem talhão nem fazenda, mas o servidor exige `area_id`.
-- O envio é recusado ("null value in column area_id") e o registro fica só no
-- aparelho, sem aviso na tela.
--
-- Efeito: só remove a exigência. Não altera nem apaga linha existente.
-- Não precisa de IPA novo: o que está pendente no aparelho é reenviado na
-- próxima sincronização. Evento de agenda ligado a uma visita que ainda não
-- subiu pode precisar de uma segunda sincronização.
--
-- Não resolve: fazendas com id numérico, tipos de produto `seed-...` e os
-- eventos que apontam para esses ids. Isso depende de correção no app.
--
-- Para aplicar: mover para `migrations/` com um carimbo de data novo.

begin;

-- Não esperar indefinidamente por um bloqueio na tabela.
set local lock_timeout = '5s';

alter table public.visit_sessions alter column area_id drop not null;
alter table public.agenda_events alter column area_id drop not null;

commit;

-- Conferência depois de aplicar (esperado: YES nas duas linhas):
--   select table_name, is_nullable from information_schema.columns
--   where table_schema = 'public' and column_name = 'area_id'
--     and table_name in ('visit_sessions', 'agenda_events');
--
-- Voltar atrás só é possível enquanto não houver linha com `area_id` vazio:
--   alter table public.visit_sessions alter column area_id set not null;
--   alter table public.agenda_events alter column area_id set not null;
