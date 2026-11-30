-- ADR-070: fotos e áudio de ocorrência chegam a quem já pode ver a ocorrência.
--
-- Fotos: bucket privado `occurrence-photos`, chave
--   {dono}/{ocorrencia}/{arquivo}
-- Áudio: bucket `occurrence-audio` já existe, chave {dono}/{ocorrencia}.m4a
--
-- As policies de leitura compartilhada consultam public.occurrences. A RLS
-- dessa tabela vale dentro da consulta, então a leitura do arquivo segue
-- `occurrences_select_authorized` (vínculo ativo, compartilhamento e plano).
-- `objects.name` fica qualificado para nunca virar coluna da subconsulta.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'occurrence-photos',
  'occurrence-photos',
  false,
  15728640,
  array['image/jpeg', 'image/png', 'image/webp', 'image/heic']
)
on conflict (id) do nothing;

drop policy if exists "occurrence photos select" on storage.objects;
create policy "occurrence photos select"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'occurrence-photos'
    and (
      (storage.foldername(objects.name))[1] = auth.uid()::text
      or exists (
        select 1
        from public.occurrences o
        where o.id::text = (storage.foldername(objects.name))[2]
          and o.user_id::text = (storage.foldername(objects.name))[1]
          and o.deleted_at is null
      )
    )
  );

drop policy if exists "occurrence photos insert own" on storage.objects;
create policy "occurrence photos insert own"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'occurrence-photos'
    and (storage.foldername(objects.name))[1] = auth.uid()::text
  );

drop policy if exists "occurrence photos update own" on storage.objects;
create policy "occurrence photos update own"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'occurrence-photos'
    and (storage.foldername(objects.name))[1] = auth.uid()::text
  )
  with check (
    bucket_id = 'occurrence-photos'
    and (storage.foldername(objects.name))[1] = auth.uid()::text
  );

drop policy if exists "occurrence photos delete own" on storage.objects;
create policy "occurrence photos delete own"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'occurrence-photos'
    and (storage.foldername(objects.name))[1] = auth.uid()::text
  );

-- Soma-se a "authenticated select own occurrence audio".
drop policy if exists "occurrence audio select shared" on storage.objects;
create policy "occurrence audio select shared"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'occurrence-audio'
    and exists (
      select 1
      from public.occurrences o
      where o.id::text = split_part(storage.filename(objects.name), '.', 1)
        and o.user_id::text = (storage.foldername(objects.name))[1]
        and o.deleted_at is null
    )
  );
