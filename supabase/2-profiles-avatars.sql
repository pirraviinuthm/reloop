-- ReLoop update 2: editable profiles and profile pictures. Run once in Supabase > SQL Editor (new query).

alter table profiles
  add column if not exists avatar_url text,
  add column if not exists phone text,
  add column if not exists bio text,
  add column if not exists area text;

-- users may edit only these columns of their own profile (never their role)
create policy "profiles: update own" on profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());
revoke update on profiles from authenticated;
grant update (name, phone, bio, area, avatar_url) on profiles to authenticated;
grant select on profiles to authenticated;

-- profile picture storage (public read, upload only into your own folder)
insert into storage.buckets(id, name, public) values ('avatars', 'avatars', true) on conflict do nothing;
create policy "avatars: public read" on storage.objects for select using (bucket_id = 'avatars');
create policy "avatars: upload to own folder" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatars: delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
