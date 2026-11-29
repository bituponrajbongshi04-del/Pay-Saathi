-- PaySaathi tutorial library: public published videos, platform-admin management.
create table if not exists public.ps_tutorial_videos (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(trim(title)) between 3 and 120),
  description text not null default '' check (length(description) <= 1200),
  youtube_video_id text not null check (youtube_video_id ~ '^[A-Za-z0-9_-]{11}$'),
  audience text not null default 'all' check (audience in ('all','customer','business')),
  sort_order integer not null default 100 check (sort_order between 0 and 100000),
  is_published boolean not null default false,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists ps_tutorial_videos_public_order_idx
  on public.ps_tutorial_videos (is_published, audience, sort_order, created_at desc);
alter table public.ps_tutorial_videos enable row level security;
revoke all on public.ps_tutorial_videos from public, anon, authenticated;
grant select on public.ps_tutorial_videos to anon, authenticated;
grant insert, update, delete on public.ps_tutorial_videos to authenticated;
drop policy if exists "Published tutorials are publicly readable" on public.ps_tutorial_videos;
create policy "Published tutorials are publicly readable"
  on public.ps_tutorial_videos for select to anon
  using (is_published = true);
drop policy if exists "Published tutorials and admin preview are readable" on public.ps_tutorial_videos;
create policy "Published tutorials and admin preview are readable"
  on public.ps_tutorial_videos for select to authenticated
  using (is_published = true or public.is_paysaathi_admin());
drop policy if exists "Platform admins manage tutorials" on public.ps_tutorial_videos;
create policy "Platform admins manage tutorials"
  on public.ps_tutorial_videos for all to authenticated
  using (public.is_paysaathi_admin())
  with check (public.is_paysaathi_admin());
