-- ReLoop update 6: one "member" account type instead of buyer/seller, plus the demo accounts.
-- Every member can both list leftovers and claim materials; admins moderate.
-- Run once in Supabase > SQL Editor (new query). Safe to run again.

-- 1. Roles are now 'member' or 'admin'. Existing buyers and sellers become members.
alter table profiles drop constraint if exists profiles_role_check;
update profiles set role = 'member' where role <> 'admin';
alter table profiles alter column role set default 'member';
alter table profiles add constraint profiles_role_check check (role in ('member', 'admin'));

-- 2. New sign-ups always start as members. Admins are still promoted manually.
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles(id, name, role)
  values (new.id, new.raw_user_meta_data->>'name', 'member')
  on conflict do nothing;
  return new;
end $$;

-- 3. Demo accounts (create them first in Authentication > Users with "Auto Confirm User" ticked).
update profiles set name = 'Kopi Sudut Cafe', role = 'member'
 where id = (select id from auth.users where email = 'demosellerreloop@gmail.com');
update profiles set name = 'Aisyah Rahman',   role = 'member'
 where id = (select id from auth.users where email = 'demobuyerreloop@gmail.com');
update profiles set name = 'Demo Admin',      role = 'admin'
 where id = (select id from auth.users where email = 'demoadminreloop@gmail.com');

-- Check: every account with its role. Expect your own account and Demo Admin as admin, everyone else member.
select u.email, p.name, p.role from auth.users u join profiles p on p.id = u.id order by p.role, p.name;
