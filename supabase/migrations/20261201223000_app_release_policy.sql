-- ADR-072 — política de versão da loja.
-- O app só lê, inclusive antes do login. Não há policy de escrita
-- para anon nem authenticated: quem atualiza a linha é o operador.
-- Seed igual à versão 1.39.0 do pubspec (o +build não entra) para
-- ninguém ser avisado nem bloqueado no dia em que isto entrar.

create table public.app_release_policy (
  platform text primary key,
  min_version text not null,
  latest_version text not null,
  store_url text not null,
  updated_at timestamptz not null default now(),
  constraint app_release_policy_platform_check
    check (platform in ('ios', 'android'))
);

alter table public.app_release_policy enable row level security;

create policy app_release_policy_select
  on public.app_release_policy
  for select
  to anon, authenticated
  using (true);

revoke all on table public.app_release_policy from public, anon, authenticated;
grant select on table public.app_release_policy to anon, authenticated;

insert into public.app_release_policy (
  platform, min_version, latest_version, store_url
) values
  (
    'ios',
    '1.39.0',
    '1.39.0',
    'https://apps.apple.com/br/app/soloforte/id6759268985'
  ),
  (
    'android',
    '1.39.0',
    '1.39.0',
    'https://play.google.com/store/apps/details?id=com.soloforte.app'
  );

notify pgrst, 'reload schema';
