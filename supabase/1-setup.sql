-- ReLoop: tables, security rules, atomic checkout, photo storage and demo data.
-- Run once in Supabase > SQL Editor.

create table if not exists profiles(
  id uuid primary key references auth.users(id) on delete cascade,
  name text,
  role text not null default 'buyer' check (role in ('buyer','seller','admin')),
  created_at timestamptz not null default now());

create table if not exists listings(
  id bigint generated always as identity primary key,
  owner uuid references auth.users(id) on delete set null default auth.uid(),
  title text not null check (char_length(title) between 3 and 80),
  category text not null check (category in ('Organic','Textile','Wood','Plastic','Metal','Paper')),
  kg numeric not null check (kg >= 0),
  price numeric not null default 0 check (price >= 0),
  seller text, area text, lat double precision, lng double precision, note text, img text,
  created_at timestamptz not null default now());

create table if not exists wanted(
  id bigint generated always as identity primary key,
  owner uuid references auth.users(id) on delete set null default auth.uid(),
  title text not null check (char_length(title) >= 3),
  category text, kg numeric not null check (kg > 0),
  who text, area text, details text,
  created_at timestamptz not null default now());

create table if not exists orders(
  id bigint generated always as identity primary key,
  code text unique not null,
  buyer uuid references auth.users(id) on delete set null default auth.uid(),
  total numeric not null, slot text,
  status text not null default 'Pending Pickup' check (status in ('Pending Pickup','Completed')),
  items jsonb not null,
  created_at timestamptz not null default now());

-- helpers
create or replace function is_admin() returns boolean
language sql security definer stable set search_path = public as
$$ select exists(select 1 from profiles where id = auth.uid() and role = 'admin') $$;

-- new sign-ups get a profile. Roles can only be buyer or seller here; admins are promoted manually (see bottom).
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles(id, name, role)
  values (new.id, new.raw_user_meta_data->>'name',
          case when new.raw_user_meta_data->>'role' = 'seller' then 'seller' else 'buyer' end)
  on conflict do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute function handle_new_user();

-- Row Level Security
alter table profiles enable row level security;
alter table listings enable row level security;
alter table wanted   enable row level security;
alter table orders   enable row level security;

create policy "profiles: own or admin read" on profiles for select using (id = auth.uid() or is_admin());

create policy "listings: public read"   on listings for select using (true);
create policy "listings: owner insert"  on listings for insert to authenticated with check (owner = auth.uid());
create policy "listings: owner/admin update" on listings for update to authenticated using (owner = auth.uid() or is_admin());
create policy "listings: owner/admin delete" on listings for delete to authenticated using (owner = auth.uid() or is_admin());

create policy "wanted: public read"   on wanted for select using (true);
create policy "wanted: owner insert"  on wanted for insert to authenticated with check (owner = auth.uid());
create policy "wanted: owner/admin delete" on wanted for delete to authenticated using (owner = auth.uid() or is_admin());

create policy "orders: own or admin read"   on orders for select to authenticated using (buyer = auth.uid() or is_admin());
create policy "orders: own or admin update" on orders for update to authenticated using (buyer = auth.uid() or is_admin());
revoke update on orders from authenticated;
grant update (status) on orders to authenticated;   -- users can only change the status column

-- Checkout runs on the server in one transaction: stock check, stock deduction, price calculation, order code.
create or replace function place_order(p_items jsonb, p_slot text) returns orders
language plpgsql security definer set search_path = public as $$
declare it jsonb; l listings; q numeric; sub numeric := 0; snap jsonb := '[]'::jsonb; o orders;
begin
  if auth.uid() is null then raise exception 'Sign in to place an order'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Your cart is empty'; end if;
  for it in select value from jsonb_array_elements(p_items) loop
    q := floor((it->>'qty')::numeric);
    if q < 1 then raise exception 'Invalid quantity'; end if;
    select * into l from listings where id = (it->>'id')::bigint for update;
    if not found then raise exception 'A listing is no longer available'; end if;
    if l.kg < q then raise exception 'Only % kg of % left', l.kg, l.title; end if;
    update listings set kg = kg - q where id = l.id;
    sub := sub + l.price * q;
    snap := snap || jsonb_build_array(jsonb_build_object('t', l.title, 'c', l.category, 'qty', q, 'p', l.price));
  end loop;
  insert into orders(code, total, slot, items)
  values ('RL' || upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6)), round(sub * 1.08, 2), p_slot, snap)
  returning * into o;
  return o;
end $$;
revoke all on function place_order(jsonb, text) from public;
grant execute on function place_order(jsonb, text) to authenticated;

-- photo storage (public read, upload only into your own folder)
insert into storage.buckets(id, name, public) values ('listing-photos', 'listing-photos', true) on conflict do nothing;
create policy "photos: public read" on storage.objects for select using (bucket_id = 'listing-photos');
create policy "photos: upload to own folder" on storage.objects for insert to authenticated
  with check (bucket_id = 'listing-photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- demo data
insert into listings(title, category, kg, price, seller, area, lat, lng, note) values
('Coffee Grounds','Organic',20,0,'Kopi Sudut Cafe','Kuala Lumpur',3.1412,101.6865,'Fresh grounds from our cafe. Great for mushroom farming or compost.'),
('Fabric Offcuts','Textile',5,3,'Jahit Kita Tailor','Subang Jaya',3.0560,101.5850,'Mixed cotton pieces, 20-60 cm, good for patchwork and bags.'),
('Wood Scraps','Wood',10,1,'Maju Furniture Works','Shah Alam',3.0800,101.5300,'Dry untreated pine offcuts for small craft builds.'),
('PET Bottles','Plastic',15,0,'Segar Drinks','Petaling Jaya',3.1100,101.6200,'Clean, sorted PET bottles ready for recycling projects.'),
('Cardboard Sheets','Paper',30,0.3,'CetakPantas Printing','Klang',3.0450,101.4450,'Misprinted A3 sheets, clean on one side.'),
('Aluminium Scraps','Metal',25,3,'Alu Prima Fabrication','Kuala Lumpur',3.1550,101.7000,'Extrusion offcuts of 10-50 cm.'),
('Denim Offcuts','Textile',12,2,'Denim Lab PJ','Petaling Jaya',3.1180,101.6400,'Mixed-wash denim pieces, ideal for bags and patches.'),
('Pallet Planks','Wood',40,0.5,'Logistik Jaya','Klang',3.0300,101.4600,'Reusable pallet planks, some surface wear.');
insert into wanted(title, category, kg, who, area, details) values
('Glass Jars','Paper',20,'EcoMaker','Kuala Lumpur','Looking for clean glass jars (500 ml and above).'),
('Plastic Bottles','Plastic',30,'GreenYouth','Petaling Jaya','Need PET bottles for a recycling project.');

-- AFTER you register your own account in the app, make it an admin (change the email):
-- update profiles set role = 'admin' where id = (select id from auth.users where email = 'you@example.com');
