-- Keep the tutorial read path to one policy and index its audit foreign key.
drop policy if exists "Platform admins manage tutorials" on public.ps_tutorial_videos;
drop policy if exists "Published tutorials and admin preview are readable" on public.ps_tutorial_videos;
create policy "Published tutorials and admin preview are readable"
  on public.ps_tutorial_videos for select to authenticated
  using (is_published = true or (select public.is_paysaathi_admin()));
create policy "Platform admins insert tutorials"
  on public.ps_tutorial_videos for insert to authenticated
  with check ((select public.is_paysaathi_admin()));
create policy "Platform admins update tutorials"
  on public.ps_tutorial_videos for update to authenticated
  using ((select public.is_paysaathi_admin()))
  with check ((select public.is_paysaathi_admin()));
create policy "Platform admins delete tutorials"
  on public.ps_tutorial_videos for delete to authenticated
  using ((select public.is_paysaathi_admin()));
create index if not exists ps_tutorial_videos_created_by_idx
  on public.ps_tutorial_videos (created_by);
