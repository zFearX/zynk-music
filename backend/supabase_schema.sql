-- Zynk Music — Schema SQL Completo (Supabase Free Tier)
-- Sincronização na Nuvem + Perfis Públicos + Seguidores / Amigos

-- 1. Backup automático de biblioteca (playlists, curtidas, histórico/Recap)
create table if not exists public.zynk_user_backups (
  user_key text primary key,
  display_name text not null default 'Usuário',
  tracks_json jsonb not null default '[]'::jsonb,
  playlists_json jsonb not null default '[]'::jsonb,
  play_events_json jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now()
);

-- 2. Perfis públicos dos usuários (aba Perfil & Encontrar Amigos)
create table if not exists public.zynk_social_profiles (
  user_id text primary key,
  display_name text not null default 'Ouvinte',
  photo_url text,
  public_playlists_json jsonb not null default '[]'::jsonb,
  top_artists_json jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now()
);

-- 3. Grafo de seguidores (quem segue quem)
create table if not exists public.zynk_social_follows (
  follower_id text not null,
  target_id text not null,
  created_at timestamptz not null default now(),
  primary key (follower_id, target_id)
);

create index if not exists idx_zynk_social_follows_target
  on public.zynk_social_follows (target_id);

-- RLS habilitado com política simples para o backend do Zynk Music
alter table public.zynk_user_backups enable row level security;
alter table public.zynk_social_profiles enable row level security;
alter table public.zynk_social_follows enable row level security;

drop policy if exists "Allow Zynk personal sync" on public.zynk_user_backups;
create policy "Allow Zynk personal sync"
  on public.zynk_user_backups
  for all
  using (true)
  with check (true);

drop policy if exists "Allow Zynk social profiles" on public.zynk_social_profiles;
create policy "Allow Zynk social profiles"
  on public.zynk_social_profiles
  for all
  using (true)
  with check (true);

drop policy if exists "Allow Zynk social follows" on public.zynk_social_follows;
create policy "Allow Zynk social follows"
  on public.zynk_social_follows
  for all
  using (true)
  with check (true);

-- 4. Feedbacks dos usuários enviados direto pelo app
create table if not exists public.zynk_feedback (
  id bigint generated always as identity primary key,
  user_id text,
  user_name text not null default 'Anônimo',
  category text not null default 'Sugestão',
  message text not null,
  platform text not null default 'unknown',
  app_version text not null default '1.2.0',
  created_at timestamptz not null default now()
);

alter table public.zynk_feedback enable row level security;

drop policy if exists "Allow Zynk feedback insert" on public.zynk_feedback;
create policy "Allow Zynk feedback insert"
  on public.zynk_feedback
  for all
  using (true)
  with check (true);

-- 5. Músicas publicadas por Criadores independentes do Zynk Music
create table if not exists public.zynk_creator_tracks (
  id text primary key,
  creator_id text not null,
  creator_name text not null,
  creator_photo_url text,
  title text not null,
  genre text not null default 'Independente',
  source text not null default 'catalog',
  source_uri text not null,
  artwork_url text,
  lyrics text,
  duration_ms integer not null default 180000,
  created_at timestamptz not null default now()
);

create index if not exists idx_zynk_creator_tracks_creator
  on public.zynk_creator_tracks (creator_id);

alter table public.zynk_creator_tracks enable row level security;

drop policy if exists "Allow Zynk creator tracks" on public.zynk_creator_tracks;
create policy "Allow Zynk creator tracks"
  on public.zynk_creator_tracks
  for all
  using (true)
  with check (true);

-- 6. Atividade ao vivo dos amigos ("Ouvindo agora")
create table if not exists public.zynk_friend_activity (
  user_id text primary key,
  display_name text not null default 'Ouvinte',
  photo_url text,
  track_json jsonb,
  is_playing boolean not null default true,
  is_visible boolean not null default true,
  updated_at timestamptz not null default now()
);

alter table public.zynk_friend_activity enable row level security;

drop policy if exists "Allow Zynk friend activity" on public.zynk_friend_activity;
create policy "Allow Zynk friend activity"
  on public.zynk_friend_activity
  for all
  using (true)
  with check (true);

-- 7. Playlists Colaborativas entre amigos
create table if not exists public.zynk_collab_playlists (
  code text primary key,
  name text not null,
  description text not null default '',
  owner_id text not null,
  owner_name text not null default 'Criador',
  cover_image_url text,
  member_ids jsonb not null default '[]'::jsonb,
  tracks_json jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.zynk_collab_playlists enable row level security;

drop policy if exists "Allow Zynk collab playlists" on public.zynk_collab_playlists;
create policy "Allow Zynk collab playlists"
  on public.zynk_collab_playlists
  for all
  using (true)
  with check (true);

-- 8. Sessões anônimas/logadas para métricas privadas do criador (/admin)
create table if not exists public.zynk_client_sessions (
  client_id text primary key,
  platform text not null default 'other',
  app_version text not null default '',
  user_id text,
  display_name text,
  first_seen_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);

create index if not exists idx_zynk_client_sessions_last_seen
  on public.zynk_client_sessions (last_seen_at desc);

alter table public.zynk_client_sessions enable row level security;

drop policy if exists "Allow Zynk client sessions" on public.zynk_client_sessions;
create policy "Allow Zynk client sessions"
  on public.zynk_client_sessions
  for all
  using (true)
  with check (true);

-- 9. Notificações dentro do app (seguidores, playlists colaborativas, criadores, Jam)
create table if not exists public.zynk_notifications (
  id text primary key,
  recipient_id text not null,
  type text not null default 'info',
  actor_id text,
  actor_name text not null default 'Zynk Music',
  actor_photo_url text,
  title text not null,
  body text not null default '',
  target_route text,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists idx_zynk_notifications_recipient
  on public.zynk_notifications (recipient_id, created_at desc);

alter table public.zynk_notifications enable row level security;

drop policy if exists "Allow Zynk notifications" on public.zynk_notifications;
create policy "Allow Zynk notifications"
  on public.zynk_notifications
  for all
  using (true)
  with check (true);
