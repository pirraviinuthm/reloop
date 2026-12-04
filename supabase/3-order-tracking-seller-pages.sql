-- ReLoop update 3: order tracking (Placed > Ready for pickup > Collected) and public seller pages.
-- Run once in Supabase > SQL Editor (new query). Run supabase-update.sql first if you have not already.

-- 1. order tracking -----------------------------------------------------------
alter table orders add column if not exists seller_ids uuid[] not null default '{}';
alter table orders add column if not exists updated_at timestamptz not null default now();
alter table orders drop constraint if exists orders_status_check;
alter table orders add constraint orders_status_check
  check (status in ('Pending Pickup','Ready for Pickup','Completed'));

-- buyers, the sellers whose material is in the order, and admins can see and update an order
drop policy if exists "orders: own or admin read" on orders;
drop policy if exists "orders: own or admin update" on orders;
create policy "orders: buyer, seller or admin read" on orders for select to authenticated
  using (buyer = auth.uid() or auth.uid() = any(seller_ids) or is_admin());
create policy "orders: buyer, seller or admin update" on orders for update to authenticated
  using (buyer = auth.uid() or auth.uid() = any(seller_ids) or is_admin());

-- status can only move forward: seller marks Ready, buyer marks Collected, admin can do either
create or replace function enforce_order_flow() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.updated_at := now();
  if new.status = old.status or is_admin() then return new; end if;
  if old.status = 'Pending Pickup' and new.status = 'Ready for Pickup' and auth.uid() = any(old.seller_ids) then return new; end if;
  if old.status = 'Ready for Pickup' and new.status = 'Completed' and old.buyer = auth.uid() then return new; end if;
  raise exception 'That status change is not allowed';
end $$;
drop trigger if exists order_flow on orders;
create trigger order_flow before update on orders for each row execute function enforce_order_flow();

-- checkout now records which sellers own the items in the order
create or replace function place_order(p_items jsonb, p_slot text) returns orders
language plpgsql security definer set search_path = public as $$
declare it jsonb; l listings; q numeric; sub numeric := 0; snap jsonb := '[]'::jsonb; owners uuid[] := '{}'; o orders;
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
    if l.owner is not null and not (l.owner = any(owners)) then owners := owners || l.owner; end if;
    snap := snap || jsonb_build_array(jsonb_build_object('t', l.title, 'c', l.category, 'qty', q, 'p', l.price));
  end loop;
  insert into orders(code, total, slot, items, seller_ids)
  values ('RL' || upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6)), round(sub * 1.08, 2), p_slot, snap, owners)
  returning * into o;
  return o;
end $$;
revoke all on function place_order(jsonb, text) from public;
grant execute on function place_order(jsonb, text) to authenticated;

-- 2. public seller profiles (name, photo, bio, area only; never email or phone) ----------
create or replace view public_profiles as
  select id, name, avatar_url, bio, area, created_at
  from profiles
  where id in (select owner from listings where owner is not null);
grant select on public_profiles to anon, authenticated;

-- OPTIONAL, for testing the seller flow with the demo listings: make your admin account their owner.
-- (change the email) Then log in as that account to see "Orders to fulfil" and mark orders ready.
-- update listings set owner = (select id from auth.users where email = 'you@example.com') where owner is null;
