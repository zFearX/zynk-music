-- Zynk Music — Schema SQL para Sincronização na Nuvem (Supabase Free Tier)
-- Cole este arquivo no SQL Editor do seu projeto Supabase e clique em "Run".

create table if not exists public.zynk_user_backups (
  user_key text primary key,
  display_name text not null default 'Usuário',
  tracks_json jsonb not null default '[]'::jsonb,
  playlists_json jsonb not null default '[]'::jsonb,
  play_events_json jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.zynk_user_backups enable row level security;

-- Política simples para uso pessoal / grupo fechado usando chave de sincronização
drop policy if exists "Allow Zynk personal sync" on public.zynk_user_backups;
create policy "Allow Zynk personal sync"
  on public.zynk_user_backups
  for all
  using (true)
  with check (true);
